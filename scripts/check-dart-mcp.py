#!/usr/bin/env python3
"""Проверка протокола и разрешённого набора без записи MCP-трафика."""
import json
import os
import selectors
import subprocess
import time
from pathlib import Path

EXPECTED_TOOLS = {
    'analyze_files', 'run_tests', 'lsp', 'list_devices', 'list_running_apps',
    'launch_app', 'stop_app', 'hot_reload', 'hot_restart',
}


def validate_tool_names(names):
    missing = EXPECTED_TOOLS - names
    extra = names - EXPECTED_TOOLS
    if missing or extra:
        raise AssertionError(
            f'MCP tools mismatch: missing={sorted(missing)}, extra={sorted(extra)}'
        )


root = Path(__file__).resolve().parent.parent
process = subprocess.Popen(
    ['bash', 'scripts/dart-mcp.sh'], cwd=root, stdin=subprocess.PIPE,
    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True,
)
assert process.stdin is not None and process.stdout is not None
stdin, stdout = process.stdin, process.stdout
selector = selectors.DefaultSelector()
selector.register(stdout, selectors.EVENT_READ)
buffer = b''
deadline = time.monotonic() + 30


def request(message):
    stdin.write((json.dumps(message) + '\n').encode())
    stdin.flush()


def response(identifier):
    global buffer
    while time.monotonic() < deadline:
        if b'\n' in buffer:
            line, buffer = buffer.split(b'\n', 1)
            message = json.loads(line)
            if message.get('id') == identifier:
                assert 'error' not in message, 'MCP вернул ошибку'
                return message['result']
            continue
        if not selector.select(max(0, deadline - time.monotonic())):
            break
        chunk = os.read(stdout.fileno(), 65536)
        if not chunk:
            break
        buffer += chunk
    raise RuntimeError('MCP не ответил вовремя')


try:
    request({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize', 'params': {
        'protocolVersion': '2025-03-26', 'capabilities': {},
        'clientInfo': {'name': 'goodmood-check', 'version': '1'},
    }})
    response(1)
    request({'jsonrpc': '2.0', 'method': 'notifications/initialized'})
    request({'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list', 'params': {}})
    names = {tool['name'] for tool in response(2)['tools']}
    validate_tool_names(names)
    print('MCP initialize + tools/list: OK; tools:', ', '.join(sorted(names)))
finally:
    os.killpg(process.pid, 15)
    try:
        process.wait(timeout=3)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, 9)
        process.wait()
