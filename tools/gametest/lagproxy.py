"""A stand-in for the internet between a farmhand and the host: a TCP and UDP
relay on 127.0.0.1 that delays everything, delays unevenly, and loses packets.
Pure standard library, no root rights (unlike `tc netem`)."""
import asyncio
import random
import threading


class LagProxy:
    """`delay` = one way, in seconds; `jitter` = up to this much more, new for
    each packet; `loss` = share of UDP packets lost. A lost TCP packet arrives
    one round trip later and holds back what follows it.
    `rate` = bytes a second on TCP (None: no limit). `silent = True` cuts the
    line without a word to either side: nothing passes, and what a side sent
    before it gave up is lost."""

    def __init__(self, target_port, delay=0.05, jitter=0.02, loss=0.01, seed=1, rate=None):
        self.target, self.delay, self.jitter, self.loss = target_port, delay, jitter, loss
        self.random = random.Random(seed)
        self.port = None
        self.rate, self.silent = rate, False
        self.lost = self.passed = 0
        self.loop = asyncio.new_event_loop()
        self.ready = threading.Event()
        self.thread = threading.Thread(target=self._serve, daemon=True)

    def __enter__(self):
        self.thread.start()
        if not self.ready.wait(5):
            raise RuntimeError("the lag proxy did not start")
        return self

    def __exit__(self, *_):
        def stop():
            for task in asyncio.all_tasks(self.loop):
                task.cancel()
            self.loop.call_later(0.2, self.loop.stop)
        self.loop.call_soon_threadsafe(stop)
        self.thread.join(5)

    def _serve(self):
        asyncio.set_event_loop(self.loop)
        self.loop.run_until_complete(self._open())
        self.ready.set()
        self.loop.run_forever()

    async def _open(self):
        for _ in range(20):     # one number free for both TCP and UDP
            server = await asyncio.start_server(self._client, "127.0.0.1", 0)
            port = server.sockets[0].getsockname()[1]
            try:
                await self.loop.create_datagram_endpoint(lambda: _Udp(self), local_addr=("127.0.0.1", port))
            except OSError:
                server.close()
                continue
            self.server, self.port = server, port
            return

    def wait(self):
        return self.delay + self.random.random() * self.jitter

    async def _client(self, reader, writer):
        if self.silent:
            writer.close()
            return
        up_reader, up_writer = await asyncio.open_connection("127.0.0.1", self.target)
        await asyncio.gather(self._pipe(reader, up_writer), self._pipe(up_reader, writer))

    async def _pipe(self, reader, writer):
        queue = asyncio.Queue()

        lost = False

        async def send():
            while True:
                due, data = await queue.get()
                await asyncio.sleep(max(0, due - self.loop.time()))
                while self.silent:
                    await asyncio.sleep(0.05)
                if lost:
                    data = None
                if data is None:
                    writer.close()
                    return
                writer.write(data)
                await writer.drain()

        async def receive():
            nonlocal lost
            last = 0
            while True:
                try:
                    data = await reader.read(1400)
                except OSError:
                    data = b""
                due = self.loop.time() + self.wait()
                if self.random.random() < self.loss:
                    due += 2 * self.delay
                last = max(last, due)       # in order
                if self.rate:
                    last += len(data) / self.rate
                if not data and self.silent:
                    lost = True
                queue.put_nowait((last, data or None))
                if not data:
                    return

        try:
            await asyncio.gather(send(), receive())
        except OSError:
            writer.close()


class _Udp(asyncio.DatagramProtocol):
    """The farmhand's side; one socket towards the host for each farmhand."""

    def __init__(self, proxy):
        self.proxy, self.ups = proxy, {}

    def connection_made(self, transport):
        self.transport = transport

    def pass_on(self, send):
        proxy = self.proxy
        if proxy.silent or proxy.random.random() < proxy.loss:
            proxy.lost += 1
            return
        proxy.passed += 1
        proxy.loop.call_later(proxy.wait(), send)

    def datagram_received(self, data, addr):
        up = self.ups.get(addr)
        if up is None:
            up = self.ups[addr] = _Up(self, addr)
            proxy = self.proxy
            up.opening = proxy.loop.create_task(proxy.loop.create_datagram_endpoint(
                lambda: up, remote_addr=("127.0.0.1", proxy.target)))
        self.pass_on(lambda: up.transport and up.transport.sendto(data))


class _Up(asyncio.DatagramProtocol):
    def __init__(self, down, addr):
        self.down, self.addr, self.transport = down, addr, None

    def connection_made(self, transport):
        self.transport = transport

    def datagram_received(self, data, _addr):
        self.down.pass_on(lambda: self.down.transport.sendto(data, self.addr))
