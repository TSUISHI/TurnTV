extends RefCounted
## Per-user loopback listener. The second process waits for an acknowledgement
## before exiting. Polling in the player never blocks on a partial request.
const HOST := "127.0.0.1"
const KEY_FILE := "user://turntvplayer.instance"
const LIMIT := 131072
var server := TCPServer.new()
var secret := ""
var clients: Array[Dictionary] = []

func _port() -> int:
    return 40000 + (OS.get_user_data_dir().hash() % 8000)

func claim() -> bool:
    if server.listen(_port(), HOST) != OK:
        return false
    secret = Crypto.new().generate_random_bytes(32).hex_encode()
    var file := FileAccess.open(KEY_FILE, FileAccess.WRITE)
    if not file:
        server.stop()
        return false
    file.store_string(secret)
    return true

func forward(path: String) -> bool:
    var deadline := Time.get_ticks_msec() + 5000
    while Time.get_ticks_msec() < deadline:
        var key := FileAccess.get_file_as_string(KEY_FILE) if FileAccess.file_exists(KEY_FILE) else ""
        if key.length() != 64:
            OS.delay_msec(30)
            continue
        var peer := StreamPeerTCP.new()
        if peer.connect_to_host(HOST, _port()) != OK:
            return false
        var sent := false
        while Time.get_ticks_msec() < deadline:
            peer.poll()
            var status := peer.get_status()
            if status == StreamPeerTCP.STATUS_CONNECTED:
                if not sent:
                    # Verify the listener before disclosing the movie path.
                    if peer.get_available_bytes() < 32:
                        OS.delay_msec(10)
                        continue
                    if peer.get_utf8_string(32) != key.left(32):
                        break
                    var data := JSON.stringify([key.right(32), path]).to_utf8_buffer()
                    peer.put_u32(data.size())
                    if peer.put_data(data) != OK:
                        return false
                    sent = true
                if peer.get_available_bytes() > 0:
                    return peer.get_u8() == 1
            elif status != StreamPeerTCP.STATUS_CONNECTING:
                if sent:
                    return false
                break
            OS.delay_msec(10)
        OS.delay_msec(30)
    return false

func poll(on_request: Callable) -> void:
    if server.is_connection_available() and clients.size() < 8:
        var connection := server.take_connection()
        connection.put_data(secret.left(32).to_utf8_buffer())
        clients.append({"peer": connection, "length": 0, "expires": Time.get_ticks_msec() + 3000})
    for i in range(clients.size() - 1, -1, -1):
        var client := clients[i]
        var peer: StreamPeerTCP = client.peer
        peer.poll()
        if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or Time.get_ticks_msec() > client.expires:
            clients.remove_at(i)
            continue
        if client.length == 0:
            if peer.get_available_bytes() < 4:
                continue
            client.length = peer.get_u32()
            if client.length < 1 or client.length > LIMIT:
                clients.remove_at(i)
                continue
        if peer.get_available_bytes() < client.length:
            continue
        clients.remove_at(i)
        var request = JSON.parse_string(peer.get_utf8_string(client.length))
        if request is Array and request.size() == 2 and request[0] == secret.right(32) and request[1] is String:
            var path: String = request[1]
            if path.is_empty() or (path.is_absolute_path() and FileAccess.file_exists(path)):
                on_request.call(path)
                peer.put_u8(1)
                continue
        peer.put_u8(0)
