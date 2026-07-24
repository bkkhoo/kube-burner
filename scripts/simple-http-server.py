#!//bin/python3

import json
import os
import resource
import socket
import threading

from http.server import HTTPServer, BaseHTTPRequestHandler
from socketserver import ThreadingMixIn

USE_HTTPS = False

class Handler(BaseHTTPRequestHandler):
   def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "Application/json")
        self.end_headers()
        total_memory, used_memory, free_memory = map(
            str, os.popen("free -h").readlines()[1].split()[1:4]
        )
        cpu_utils = os.popen("top -b -n 1").readlines()[2].split(",")
        cpu_idle = [float(item.strip().split()[0]) for item in cpu_utils if "id" in item or "wa" in item]
        payload = {
            "hostname": socket.gethostname(),
            "cpuCount": os.cpu_count(),
            "cpuUtilization": "{:.2f}%".format(100 - sum(cpu_idle)),
            "totalMemory": total_memory,
            "usedMemory": used_memory,
            "freeMemory": free_memory,
            "serverThreadCount": threading.active_count()
        }
        self.wfile.write((json.dumps(payload)).encode())

class ThreadingSimpleServer(ThreadingMixIn, HTTPServer):
    pass

def run():
    server = ThreadingSimpleServer(('0.0.0.0', 8888), Handler)
    if USE_HTTPS:
        import ssl
        server.socket = ssl.wrap_socket(server.socket, keyfile='./key.pem', certfile='./cert.pem', server_side=True)
    server.serve_forever()

if __name__ == '__main__':
    run()
