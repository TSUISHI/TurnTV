#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/json.hpp>
#include <godot_cpp/classes/stream_peer_tcp.hpp>
#include <godot_cpp/godot.hpp>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstring>
#include <deque>
#include <mutex>
#include <thread>
#ifdef _WIN32
#include <string>
std::wstring shortcut_target(const wchar_t *filename);
#endif

using namespace godot;

class TurnTVReceiver : public RefCounted {
    GDCLASS(TurnTVReceiver, RefCounted)
    std::thread worker;
    std::atomic<bool> stopping{false};
    std::mutex mutex;
    std::condition_variable space;
    std::deque<Dictionary> packets;

    // Only this thread touches the socket until stop() joins it. Never block
    // on an incomplete packet: a seek must also interrupt a stalled decoder.
    bool read_exact(const Ref<StreamPeerTCP> &peer, int size, PackedByteArray &data) {
        int offset = 0;
        while (offset < size && !stopping) {
            peer->poll();
            if (peer->get_status() != StreamPeerSocket::STATUS_CONNECTED) return false;
            int count = std::min(size - offset, peer->get_available_bytes());
            if (count <= 0) {
                std::this_thread::sleep_for(std::chrono::milliseconds(1));
                continue;
            }
            Array part = peer->get_data(count);
            if (int(part[0]) != OK) return false;
            PackedByteArray bytes = part[1];
            if (bytes.size() != count) return false;
            if (count == size) {
                data = bytes;
                return true;
            }
            if (!offset) data.resize(size);
            std::memcpy(data.ptrw() + offset, bytes.ptr(), count);
            offset += count;
        }
        return offset == size;
    }

    bool receive(const Ref<StreamPeerTCP> &peer, Dictionary &packet) {
        PackedByteArray prefix, json, body;
        if (!read_exact(peer, 4, prefix)) return false;
        int64_t length = prefix.decode_u32(0);
        if (length < 1 || length > 4096 || !read_exact(peer, int(length), json)) return false;
        Variant header = JSON::parse_string(json.get_string_from_utf8());
        if (header.get_type() != Variant::DICTIONARY) return false;
        packet = header;
        int64_t size = packet.get("bytes", -1);
        if (size < 0 || size > 1048576 || !read_exact(peer, int(size), body)) return false;
        if (String(packet.get("type", "")) == "video") {
            int height = packet.get("height", 0);
            if (int(packet.get("width", 0)) != 560 || (height != 210 && height != 420)
                    || size != 560 * height * 3) return false;
            packet["image"] = Image::create_from_data(560, height, false, Image::FORMAT_RGB8, body);
        } else {
            packet["data"] = body;
        }
        return true;
    }

    void run(Ref<StreamPeerTCP> peer) {
        while (!stopping) {
            Dictionary packet;
            if (!receive(peer, packet)) {
                packet.clear();
                packet["type"] = "error";
                packet["message"] = "Invalid or incomplete decoder packet";
            }
            String type = packet.get("type", "");
            std::unique_lock<std::mutex> lock(mutex);
            space.wait(lock, [this] { return stopping || packets.size() < 16; });
            if (stopping) return;
            packets.push_back(packet);
            if (type == "error" || type == "eof") return;
        }
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("start", "peer"), &TurnTVReceiver::start);
        ClassDB::bind_method(D_METHOD("take"), &TurnTVReceiver::take);
        ClassDB::bind_method(D_METHOD("stop"), &TurnTVReceiver::stop);
#ifdef _WIN32
        ClassDB::bind_method(D_METHOD("shortcut_path", "path"), &TurnTVReceiver::shortcut_path);
#endif
    }

public:
#ifdef _WIN32
    String shortcut_path(const String &path) const {
        return String(shortcut_target(path.replace("/", "\\").wide_string().get_data()).c_str());
    }
#endif

    void start(Ref<StreamPeerTCP> peer) {
        stop();
        stopping = false;
        worker = std::thread(&TurnTVReceiver::run, this, peer);
    }

    Dictionary take() {
        std::lock_guard<std::mutex> lock(mutex);
        if (packets.empty()) return {};
        Dictionary packet = packets.front();
        packets.pop_front();
        space.notify_one();
        return packet;
    }

    void stop() {
        {
            std::lock_guard<std::mutex> lock(mutex);
            stopping = true;
        }
        space.notify_all();
        if (worker.joinable()) worker.join();
        packets.clear();
    }

    ~TurnTVReceiver() override { stop(); }
};

extern "C" GDExtensionBool GDE_EXPORT turntv_init(GDExtensionInterfaceGetProcAddress get_proc,
        GDExtensionClassLibraryPtr library, GDExtensionInitialization *init) {
    GDExtensionBinding::InitObject binding(get_proc, library, init);
    binding.register_initializer([](ModuleInitializationLevel level) {
        if (level == MODULE_INITIALIZATION_LEVEL_SCENE) GDREGISTER_CLASS(TurnTVReceiver);
    });
    binding.register_terminator([](ModuleInitializationLevel) {});
    binding.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
    return binding.init();
}
