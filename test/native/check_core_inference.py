"""Adaptador de prueba por tubería. Core en memoria, sin TLS, archivos ni modelo."""
import json
import sys
import threading
import time
from types import SimpleNamespace as Record

from castlearq.lan.inference import Inference, Lease
from castlearq.lan.policy import Route, route_for


class Runtime:
    max_message_bytes = 4096

    def __init__(self):
        self.run_lock = threading.Lock()
        self.stopping = threading.Event()
        self.release = threading.Event()
        self.admitted = Record(request=object(), revision=1)
        self.sessions = Record(begin_turn=lambda sid, owner: Record(session=self),
                               end_turn=lambda entry: None)
        self.observer = Record(prolonged_chat_quarantined=lambda: False)

    def reserve(self):
        return self.run_lock.acquire(False)

    def revision(self, request):
        return self.admitted.revision

    def prepare(self, request, lan_check):
        lan_check()
        return Record(profile=self.admitted)

    def register_remote(self, sid, owner, opened):
        self.sid = sid

    def close_remote(self, sid, owner):
        assert sid == self.sid

    def send(self, prompt, *, _stream, **kwargs):
        if prompt == "esperar":
            assert self.release.wait(5)
            return
        _stream.turn_count_before = _stream.job.session.count
        self.frames = [frame for _, frame in _stream.start_frames()]
        self.frames.extend(frame for _, frame in _stream.delta_frames("¡Bien!"))
        _stream.publish(lambda: None)
        _stream.committed = (_stream.job.session.count, 3)
        self.frames.append(_stream.terminal_frame(None))


def main():
    runtime = Runtime()
    ready = threading.Event()
    core = Inference(runtime, ready.set)
    lease = Lease("test", "test", 1, int(time.time()) + 500,
                  time.monotonic() + 500, runtime.admitted, object())
    seen = set()
    try:
        for line in sys.stdin:
            method, path, body = json.loads(line)
            version, route = route_for(method.encode(), path.encode())
            assert version == 2
            seen.add(route)
            sid = path.split("/")[4] if path.startswith("/lan/v2/sessions/") else None
            ready.clear()
            result = core.dispatch(lease, route, sid, body)
            if route == Route.STREAM and body["prompt"] == "esperar":
                # El turno ya se registró. Dejar libre el hilo de control.
                reply = [200, None]
            elif route == Route.CANCEL:
                assert result[0] == 202
                runtime.release.set()
                assert ready.wait(5)
                reply = result
            elif route in (Route.OPEN, Route.STREAM):
                assert ready.wait(5)
                status, data = result.result
                reply = [status, b"".join(runtime.frames).decode() if route == Route.STREAM else data]
            else:
                reply = result
            print(json.dumps(reply), flush=True)
        assert seen == {Route.MODELS, Route.OPEN, Route.STREAM, Route.SESSION, Route.CANCEL, Route.DELETE}
    finally:
        runtime.release.set()
        core.shutdown()


if __name__ == "__main__":
    main()
