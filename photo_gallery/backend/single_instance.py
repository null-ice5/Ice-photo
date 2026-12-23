"""Single-instance IPC via QLocalServer / QLocalSocket for fast Open-With forwarding."""

from __future__ import annotations

import json

from PySide6.QtCore import QByteArray, QObject, Signal, Slot
from PySide6.QtNetwork import QLocalServer, QLocalSocket

DEFAULT_SERVER_NAME = "IcePhoto_SingleInstance_v1"
ACTIVATE_TOKEN = "__ACTIVATE__"


def try_forward_to_primary(
    file_path: str | None = None,
    server_name: str = DEFAULT_SERVER_NAME,
    connect_timeout_ms: int = 150,
) -> bool:
    """Attempt to forward an activation or file-open payload to an already-running instance.

    Returns True if a running primary instance received the message (caller should exit),
    or False if no active instance is listening.
    """
    socket = QLocalSocket()
    socket.connectToServer(server_name)
    if not socket.waitForConnected(connect_timeout_ms):
        socket.abort()
        return False

    payload = (
        {"action": "open_file", "path": file_path}
        if file_path
        else {"action": "activate", "path": ACTIVATE_TOKEN}
    )
    raw = (json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8")
    socket.write(QByteArray(raw))
    socket.flush()
    socket.waitForBytesWritten(300)
    # Wait briefly for the primary instance's ACK so the named pipe never closes before read
    socket.waitForReadyRead(300)
    if socket.bytesAvailable() > 0:
        socket.readAll()
    socket.disconnectFromServer()
    if socket.state() != QLocalSocket.LocalSocketState.UnconnectedState:
        socket.waitForDisconnected(100)
    return True


class SingleInstanceServer(QObject):
    """Primary-instance local IPC listener receiving Open-With file paths & activations."""

    openFileRequested = Signal(str)
    activateRequested = Signal()

    def __init__(
        self,
        server_name: str = DEFAULT_SERVER_NAME,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._server_name = server_name
        self._server = QLocalServer(self)
        self._server.newConnection.connect(self._on_new_connection)
        self._buffers: dict[QLocalSocket, bytearray] = {}
        self._running = False

    @property
    def server_name(self) -> str:
        return self._server_name

    @property
    def is_listening(self) -> bool:
        return self._running and self._server.isListening()

    def start(self) -> bool:
        """Clean up any stale socket from a crashed previous run and start listening."""
        if self._running:
            return True
        QLocalServer.removeServer(self._server_name)
        if not self._server.listen(self._server_name):
            return False
        self._running = True
        return True

    def stop(self) -> None:
        """Close the local server and clean up any active client sockets."""
        if not self._running:
            return
        self._running = False
        for sock in list(self._buffers.keys()):
            try:
                sock.readyRead.disconnect(self._on_client_ready_read)
            except (RuntimeError, TypeError):
                pass
            try:
                sock.disconnected.disconnect(self._on_client_disconnected)
            except (RuntimeError, TypeError):
                pass
            try:
                sock.abort()
            except Exception:
                pass
        self._buffers.clear()
        if self._server.isListening():
            self._server.close()
        QLocalServer.removeServer(self._server_name)

    @Slot()
    def _on_new_connection(self) -> None:
        while self._server.hasPendingConnections():
            client = self._server.nextPendingConnection()
            if client is None:
                continue
            self._buffers[client] = bytearray()
            client.readyRead.connect(self._on_client_ready_read)
            client.disconnected.connect(self._on_client_disconnected)
            if client.bytesAvailable() > 0:
                self._on_ready_read(client)
            if client.state() == QLocalSocket.LocalSocketState.UnconnectedState:
                self._on_disconnected(client)

    @Slot()
    def _on_client_ready_read(self) -> None:
        client = self.sender()
        if isinstance(client, QLocalSocket):
            self._on_ready_read(client)

    @Slot()
    def _on_client_disconnected(self) -> None:
        client = self.sender()
        if isinstance(client, QLocalSocket):
            self._on_disconnected(client)

    def _on_ready_read(self, client: QLocalSocket) -> None:
        buf = self._buffers.get(client)
        if buf is None:
            return
        chunk = bytes(client.readAll())
        if not chunk:
            return
        buf.extend(chunk)
        # Process complete newline-delimited JSON messages
        processed = False
        while b"\n" in buf:
            line, _, rest = buf.partition(b"\n")
            buf[:] = rest
            self._handle_message(line)
            processed = True
        if processed and client.state() == QLocalSocket.LocalSocketState.ConnectedState:
            client.write(QByteArray(b"OK\n"))
            client.flush()

    def _on_disconnected(self, client: QLocalSocket) -> None:
        buf = self._buffers.pop(client, None)
        if buf is not None:
            if client.isOpen() and client.bytesAvailable() > 0:
                remaining = bytes(client.readAll())
                if remaining:
                    buf.extend(remaining)
            if buf:
                # Handle trailing payload even if sender omitted newline
                self._handle_message(bytes(buf))
        try:
            client.readyRead.disconnect(self._on_client_ready_read)
        except (RuntimeError, TypeError):
            pass
        try:
            client.disconnected.disconnect(self._on_client_disconnected)
        except (RuntimeError, TypeError):
            pass
        client.deleteLater()

    def _handle_message(self, raw_bytes: bytes) -> None:
        if not self._running:
            return
        text = raw_bytes.decode("utf-8", errors="replace").strip()
        if not text:
            return
        if text == ACTIVATE_TOKEN:
            self.activateRequested.emit()
            return
        try:
            data = json.loads(text)
        except json.JSONDecodeError:
            # Treat plain path string fallback cleanly
            self.openFileRequested.emit(text)
            return

        if not isinstance(data, dict):
            return
        action = str(data.get("action", "")).strip().lower()
        path = str(data.get("path", "")).strip()
        if action == "open_file" and path and path != ACTIVATE_TOKEN:
            self.openFileRequested.emit(path)
        else:
            self.activateRequested.emit()
