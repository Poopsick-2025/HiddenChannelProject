import json
import socket
import ssl
import sys
import base64
import os

ns = sys.argv[1] if len(sys.argv) > 1 else "hiddenchannel"
path = "/rooms/" + ns
ctx = ssl.create_default_context()
raw = socket.create_connection(("relay.open-rooms.dev", 443), timeout=10)
sock = ctx.wrap_socket(raw, server_hostname="relay.open-rooms.dev")
key = base64.b64encode(os.urandom(16)).decode()
req = (
    "GET " + path + " HTTP/1.1\r\n"
    "Host: relay.open-rooms.dev\r\n"
    "Upgrade: websocket\r\n"
    "Connection: Upgrade\r\n"
    "Sec-WebSocket-Key: " + key + "\r\n"
    "Sec-WebSocket-Version: 13\r\n\r\n"
)
sock.sendall(req.encode())
head = b""
while b"\r\n\r\n" not in head:
    head += sock.recv(4096)
print(head.split(b"\r\n")[0].decode(), flush=True)

hello = json.dumps({"type": "hello", "slug": "python-listener"})
mask = os.urandom(4)
data = hello.encode()
frame = bytes([0x81, 0x80 | len(data)]) + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data))
sock.sendall(frame)

sock.settimeout(20)
try:
    while True:
        h = sock.recv(2)
        if len(h) < 2:
            break
        ln = h[1] & 0x7F
        if ln == 126:
            ln = int.from_bytes(sock.recv(2), "big")
        elif ln == 127:
            ln = int.from_bytes(sock.recv(8), "big")
        payload = b""
        while len(payload) < ln:
            payload += sock.recv(ln - len(payload))
        text = payload.decode("utf-8", "replace")
        print("FRAME", text[:300], flush=True)
        try:
            msg = json.loads(text)
            if msg.get("type") == "message" and msg.get("payload", "").startswith("r:M"):
                print("GOT_GAME_MESSAGE", msg["payload"][:120], flush=True)
                break
        except Exception:
            pass
except Exception as e:
    print("ERR", e, flush=True)
sock.close()
