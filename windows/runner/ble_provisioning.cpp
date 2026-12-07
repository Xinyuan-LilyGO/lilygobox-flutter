#include "ble_provisioning.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Devices.Bluetooth.Advertisement.h>
#include <winrt/Windows.Devices.Bluetooth.GenericAttributeProfile.h>
#include <winrt/Windows.Devices.Radios.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Storage.Streams.h>
#include <windows.h>

#include <algorithm>
#include <array>
#include <chrono>
#include <cstdio>
#include <functional>
#include <iomanip>
#include <iostream>
#include <map>
#include <mutex>
#include <queue>
#include <sstream>
#include <string>

#include "window_messages.h"

namespace {
using namespace winrt;
using namespace Windows::Devices::Bluetooth;
using namespace Windows::Devices::Bluetooth::Advertisement;
using namespace Windows::Devices::Bluetooth::GenericAttributeProfile;
using namespace Windows::Devices::Radios;
using namespace Windows::Storage::Streams;
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
using Reply = std::unique_ptr<flutter::MethodResult<Value>>;

constexpr guid Uuid(uint32_t number) {
  return {0x7a6c0000 + number, 0x4c49, 0x4c59,
          {0x47, 0x4f, 0x42, 0x4f, 0x58, 0x00, 0x00, 0x01}};
}

constexpr std::array<uint8_t, 16> kServiceDataUuid{
    0x01, 0x00, 0x00, 0x58, 0x4f, 0x42, 0x4f, 0x47,
    0x59, 0x4c, 0x49, 0x4c, 0x01, 0x00, 0x6c, 0x7a};

std::vector<uint8_t> Bytes(const IBuffer& buffer) {
  auto reader = DataReader::FromBuffer(buffer);
  std::vector<uint8_t> bytes(reader.UnconsumedBufferLength());
  if (!bytes.empty()) reader.ReadBytes(bytes);
  return bytes;
}

std::string Text(const IBuffer& buffer) {
  const auto bytes = Bytes(buffer);
  return {bytes.begin(), bytes.end()};
}

std::string Address(uint64_t address) {
  char formatted[18];
  snprintf(formatted, sizeof(formatted), "%02X:%02X:%02X:%02X:%02X:%02X",
           static_cast<unsigned>((address >> 40) & 0xff),
           static_cast<unsigned>((address >> 32) & 0xff),
           static_cast<unsigned>((address >> 24) & 0xff),
           static_cast<unsigned>((address >> 16) & 0xff),
           static_cast<unsigned>((address >> 8) & 0xff),
           static_cast<unsigned>(address & 0xff));
  return formatted;
}

struct Session {
  BluetoothLEDevice device{nullptr};
  GattSession gatt_session{nullptr};
  GattDeviceService service{nullptr};
  GattCharacteristic command{nullptr};
  BluetoothLEDevice::ConnectionStatusChanged_revoker connection_changed;
  std::array<GattCharacteristic, 2> notify_characteristics{nullptr, nullptr};
  std::array<GattCharacteristic::ValueChanged_revoker, 2> subscriptions;

  ~Session() {
    connection_changed.revoke();
    for (auto& subscription : subscriptions) subscription.revoke();
    notify_characteristics = {nullptr, nullptr};
    try {
      if (gatt_session) gatt_session.Close();
    } catch (const hresult_error&) {
    }
    try {
      if (service) service.Close();
    } catch (const hresult_error&) {
    }
    try {
      if (device) device.Close();
    } catch (const hresult_error&) {
    }
  }
};

void Log(const std::string& message) {
  const auto line = std::string("[BleProvisioning] ") + message + "\n";
  OutputDebugStringA(line.c_str());
  std::cerr << line;
}

std::string Hex(HRESULT code) {
  std::ostringstream stream;
  stream << "0x" << std::uppercase << std::hex << std::setw(8)
         << std::setfill('0') << static_cast<unsigned long>(code);
  return stream.str();
}

std::string Status(GattCommunicationStatus status) {
  std::ostringstream stream;
  stream << static_cast<int>(status);
  switch (status) {
    case GattCommunicationStatus::Success:
      stream << " (Success)";
      break;
    case GattCommunicationStatus::Unreachable:
      stream << " (Unreachable)";
      break;
    case GattCommunicationStatus::ProtocolError:
      stream << " (ProtocolError)";
      break;
    case GattCommunicationStatus::AccessDenied:
      stream << " (AccessDenied)";
      break;
  }
  return stream.str();
}

std::string AddressTypeName(BluetoothAddressType type) {
  switch (type) {
    case BluetoothAddressType::Public:
      return "Public";
    case BluetoothAddressType::Random:
      return "Random";
    case BluetoothAddressType::Unspecified:
      return "Unspecified";
  }
  return "Unknown";
}

bool IsTransient(HRESULT code) { return code == HRESULT_FROM_WIN32(ERROR_BAD_COMMAND); }

bool IsTransient(GattCommunicationStatus status) {
  return status == GattCommunicationStatus::Unreachable ||
         status == GattCommunicationStatus::ProtocolError;
}
}  // namespace

class BleProvisioning::Client : public std::enable_shared_from_this<Client> {
 public:
  Client(HWND window, flutter::BinaryMessenger* messenger)
      : window_(window), channel_(messenger, "lilygobox/ble_provisioning",
                                 &flutter::StandardMethodCodec::GetInstance()) {}

  void Register() {
    channel_.SetMethodCallHandler([weak = weak_from_this()](const auto& call,
                                                           Reply reply) {
      if (const auto self = weak.lock()) self->Handle(call, std::move(reply));
    });
  }

  void Close() {
    channel_.SetMethodCallHandler(nullptr);
    closed_ = true;
    {
      const std::lock_guard lock(queue_mutex_);
      window_ = nullptr;
      queue_ = {};
    }
    Disconnect();
  }

  void Dispatch() {
    std::queue<std::function<void(Client&)>> pending;
    {
      const std::lock_guard lock(queue_mutex_);
      pending.swap(queue_);
    }
    while (!pending.empty()) {
      pending.front()(*this);
      pending.pop();
    }
  }

 private:
  void Post(std::function<void(Client&)> action) {
    const std::lock_guard lock(queue_mutex_);
    if (!window_) return;
    if (queue_.empty() && !PostMessageW(window_, lilygobox::messages::kBleDispatch,
                                       0, 0)) return;
    queue_.push(std::move(action));
  }

  void Emit(const char* method, Value value) {
    if (!closed_) channel_.InvokeMethod(method, std::make_unique<Value>(std::move(value)));
  }

  void Handle(const flutter::MethodCall<Value>& call, Reply reply) {
    const auto& method = call.method_name();
    if (method == "checkAvailability") {
      CheckAvailability(shared_from_this(), std::move(reply));
    } else if (method == "connectAndReadInfo") {
      const auto address = std::get_if<std::string>(call.arguments());
      const auto found = address ? addresses_.find(*address) : addresses_.end();
      if (found == addresses_.end()) {
        reply->Error("unknown_device");
        return;
      }
      const auto [number, type] = found->second;
      Disconnect();
      Connect(shared_from_this(), std::move(reply), number, type, connection_id_);
    } else if (method == "scanWifi" || method == "provisionWifi" || method == "pair" ||
               method == "status") {
      const auto payload = std::get_if<std::string>(call.arguments());
      if (!session_ || ((method == "provisionWifi" || method == "pair") && !payload)) {
        reply->Error("invalid_command");
        return;
      }
      Write(shared_from_this(), std::move(reply), session_->command,
            method == "scanWifi" ? R"({"cmd":"scan"})" :
            method == "status" ? R"({"cmd":"status"})" : *payload,
            connection_id_);
    } else {
      try {
        if (method == "startScan") {
          StartScan();
        } else if (method == "stopScan") {
          StopScan();
        } else if (method == "disconnect") {
          Disconnect();
        } else {
          reply->NotImplemented();
          return;
        }
        reply->Success();
      } catch (const hresult_error&) {
        StopScan();
        reply->Error("ble_operation_failed");
      }
    }
  }

  static fire_and_forget CheckAvailability(std::shared_ptr<Client> self,
                                          Reply reply) {
    bool available = false;
    try {
      const auto adapter = co_await BluetoothAdapter::GetDefaultAsync();
      if (adapter && adapter.IsLowEnergySupported() && adapter.IsCentralRoleSupported()) {
        const auto radio = co_await adapter.GetRadioAsync();
        available = radio && radio.State() == RadioState::On;
      }
    } catch (const hresult_error&) {
    }
    if (!self->closed_) reply->Success(Value(available));
  }

  void StartScan() {
    Disconnect();
    addresses_.clear();
    watcher_ = BluetoothLEAdvertisementWatcher();
    watcher_.ScanningMode(BluetoothLEScanningMode::Active);
    const auto weak = weak_from_this();
    const auto id = scan_id_;
    received_ = watcher_.Received(auto_revoke, [weak, id](const auto&, const auto& args) {
      try {
        const auto advertisement = args.Advertisement();
        bool matches = false;
        for (const auto& uuid : advertisement.ServiceUuids()) {
          if (uuid == Uuid(1)) matches = true;
        }
        std::vector<uint8_t> service_data;
        for (const auto& section : advertisement.GetSectionsByType(0x21)) {
          const auto bytes = Bytes(section.Data());
          if (bytes.size() >= kServiceDataUuid.size() &&
              std::equal(kServiceDataUuid.begin(), kServiceDataUuid.end(), bytes.begin())) {
            matches = true;
            service_data.assign(bytes.begin() + kServiceDataUuid.size(), bytes.end());
            break;
          }
        }
        const bool scan_response = args.IsScanResponse();
        if (!matches && !scan_response) return;
        const auto number = args.BluetoothAddress();
        const auto type = args.BluetoothAddressType();
        const auto address = Address(number);
        const auto name = to_string(advertisement.LocalName());
        const auto rssi = static_cast<int32_t>(args.RawSignalStrengthInDBm());
        if (const auto self = weak.lock()) {
          self->Post([id, matches, number, type, address, name, rssi,
                      data = std::move(service_data)](Client& client) {
            if (id != client.scan_id_) return;
            if (matches) client.addresses_[address] = {number, type};
            if (!client.addresses_.count(address)) return;
            client.Emit("device", Value(Map{{Value("address"), Value(address)},
                                            {Value("name"), Value(name)},
                                            {Value("rssi"), Value(rssi)},
                                            {Value("serviceData"), Value(data)}}));
          });
        }
      } catch (const hresult_error& ex) {
        Log("Advertisement callback failed: HRESULT=" + Hex(ex.code()));
      }
    });
    stopped_ = watcher_.Stopped(auto_revoke, [weak, id](const auto&, const auto&) {
      try {
        if (const auto self = weak.lock()) {
          self->Post([id](Client& client) {
            if (id != client.scan_id_) return;
            client.StopScan();
            client.Emit("scanStopped", Value());
          });
        }
      } catch (const hresult_error& ex) {
        Log("Advertisement stopped callback failed: HRESULT=" + Hex(ex.code()));
      }
    });
    watcher_.Start();
    Log("Advertisement watcher started");
  }

  void StopScan() {
    ++scan_id_;
    received_.revoke();
    stopped_.revoke();
    if (!watcher_) return;
    try {
      watcher_.Stop();
      Log("Advertisement watcher stopped");
    } catch (const hresult_error&) {
      Log("Advertisement watcher Stop failed");
    }
    watcher_ = nullptr;
  }

  void Disconnect() {
    StopScan();
    ++connection_id_;
    Log("Disconnect: releasing BLE session");
    session_.reset();
  }

  void RequireCurrent(uint64_t id) const {
    if (closed_ || id != connection_id_) throw hresult_canceled();
  }

  static Windows::Foundation::IAsyncOperation<GattCharacteristic> FindCharacteristic(
      GattDeviceService service, uint32_t number) {
    try {
      const auto result = co_await service.GetCharacteristicsForUuidAsync(
          Uuid(number), BluetoothCacheMode::Uncached);
      const auto status = result.Status();
      const auto count = result.Characteristics().Size();
      Log("FindCharacteristic(" + std::to_string(number) + "): status=" +
          Status(status) + ", count=" + std::to_string(count));
      if (status == GattCommunicationStatus::Success && count != 0) {
        co_return result.Characteristics().GetAt(0);
      }
    } catch (const hresult_error& ex) {
      Log("GetCharacteristicsForUuidAsync(" + std::to_string(number) +
          ") threw HRESULT=" + Hex(ex.code()));
    }

    try {
      const auto result = co_await service.GetCharacteristicsAsync(
          BluetoothCacheMode::Uncached);
      const auto status = result.Status();
      const auto characteristics = result.Characteristics();
      const auto count = characteristics.Size();
      Log("GetCharacteristicsAsync(" + std::to_string(number) +
          "): status=" + Status(status) + ", count=" + std::to_string(count));
      if (status == GattCommunicationStatus::Success) {
        for (uint32_t index = 0; index < count; ++index) {
          const auto characteristic = characteristics.GetAt(index);
          if (characteristic.Uuid() == Uuid(number)) {
            co_return characteristic;
          }
        }
      }
    } catch (const hresult_error& ex) {
      Log("GetCharacteristicsAsync(" + std::to_string(number) +
          ") threw HRESULT=" + Hex(ex.code()));
    }
    throw hresult_error(E_FAIL);
  }

  static Windows::Foundation::IAsyncOperation<GattDeviceService> FindPrimaryService(
      BluetoothLEDevice device) {
    HRESULT last_error = E_FAIL;
    for (int attempt = 1; attempt <= 2; ++attempt) {
      bool retry = false;
      try {
        const auto result = co_await device.GetGattServicesForUuidAsync(
            Uuid(1), BluetoothCacheMode::Uncached);
        const auto status = result.Status();
        const auto services = result.Services();
        const auto count = services.Size();
        Log("GetGattServicesForUuidAsync attempt " + std::to_string(attempt) +
            ": status=" + Status(status) + ", count=" + std::to_string(count));
        if (status == GattCommunicationStatus::Success && count != 0) {
          co_return services.GetAt(0);
        }
        retry = IsTransient(status);
        last_error = E_FAIL;
      } catch (const hresult_error& ex) {
        last_error = ex.code();
        retry = IsTransient(ex.code());
        Log("GetGattServicesForUuidAsync attempt " + std::to_string(attempt) +
            " threw HRESULT=" + Hex(ex.code()));
      }

      try {
        const auto result = co_await device.GetGattServicesAsync(
            BluetoothCacheMode::Uncached);
        const auto status = result.Status();
        const auto services = result.Services();
        const auto count = services.Size();
        Log("GetGattServicesAsync attempt " + std::to_string(attempt) +
            ": status=" + Status(status) + ", count=" + std::to_string(count));
        if (status == GattCommunicationStatus::Success) {
          GattDeviceService matching{nullptr};
          for (uint32_t index = 0; index < count; ++index) {
            const auto service = services.GetAt(index);
            if (!matching && service.Uuid() == Uuid(1)) {
              matching = service;
            } else {
              try {
                service.Close();
              } catch (const hresult_error&) {
              }
            }
          }
          if (matching) co_return matching;
        }
        retry = retry || IsTransient(status);
        if (!retry) last_error = E_FAIL;
      } catch (const hresult_error& ex) {
        last_error = ex.code();
        retry = retry || IsTransient(ex.code());
        Log("GetGattServicesAsync attempt " + std::to_string(attempt) +
            " threw HRESULT=" + Hex(ex.code()));
      }

      if (retry && attempt == 1) {
        co_await winrt::resume_after(std::chrono::milliseconds(250));
      } else {
        break;
      }
    }
    throw hresult_error(last_error);
  }

  static fire_and_forget Connect(std::shared_ptr<Client> self, Reply reply,
                                 uint64_t address, BluetoothAddressType type,
                                 uint64_t id) {
    std::string step = "create session";
    try {
      auto session = std::make_unique<Session>();
      step = "FromBluetoothAddressAsync";
      std::ostringstream address_log;
      address_log << "FromBluetoothAddressAsync: address=0x" << std::uppercase
                  << std::hex << std::setw(12) << std::setfill('0') << address
                  << ", BluetoothAddressType=" << AddressTypeName(type);
      Log(address_log.str());
      if (type == BluetoothAddressType::Unspecified) {
        session->device = co_await BluetoothLEDevice::FromBluetoothAddressAsync(address);
      } else {
        session->device = co_await BluetoothLEDevice::FromBluetoothAddressAsync(address, type);
      }
      self->RequireCurrent(id);
      Log("FromBluetoothAddressAsync: device=" +
          std::string(session->device ? "non-null" : "null"));
      if (!session->device) {
        throw hresult_error(E_FAIL);
      }
      step = "GattSession::FromDeviceIdAsync";
      try {
        session->gatt_session = co_await GattSession::FromDeviceIdAsync(
            session->device.BluetoothDeviceId());
        if (session->gatt_session) {
          session->gatt_session.MaintainConnection(true);
          Log("GattSession created; MaintainConnection=true");
        }
      } catch (const hresult_error& ex) {
        Log("GattSession setup failed: " + Hex(ex.code()));
      }
      step = "FindPrimaryService";
      session->service = co_await FindPrimaryService(session->device);
      self->RequireCurrent(id);
      step = "FindCharacteristic(info)";
      const auto info = co_await FindCharacteristic(session->service, 2);
      self->RequireCurrent(id);
      step = "FindCharacteristic(command)";
      session->command = co_await FindCharacteristic(session->service, 3);
      self->RequireCurrent(id);
      const auto weak = self->weak_from_this();
      for (size_t index = 0; index < session->subscriptions.size(); ++index) {
        step = "FindCharacteristic(" + std::to_string(4 + index) + ")";
        const auto characteristic = co_await FindCharacteristic(
            session->service, 4 + static_cast<uint32_t>(index));
        self->RequireCurrent(id);
        const auto method = index == 0 ? "wifi" : "status";
        session->notify_characteristics[index] = characteristic;
        session->subscriptions[index] = characteristic.ValueChanged(
            auto_revoke, [weak, id, method](const auto&, const auto& args) {
              try {
                if (const auto client = weak.lock()) {
                  const auto text = Text(args.CharacteristicValue());
                  Log("ValueChanged(" + std::string(method) + "): " +
                      std::to_string(text.size()) + " bytes");
                  client->Post([id, method, text](Client& target) {
                    if (id == target.connection_id_ && target.session_) {
                      target.Emit(method, Value(text));
                    }
                  });
                }
              } catch (const hresult_error& ex) {
                Log("ValueChanged callback failed: HRESULT=" + Hex(ex.code()));
              }
            });
        step = "WriteClientCharacteristicConfigurationDescriptorAsync(" +
            std::to_string(4 + index) + ")";
        const auto subscribed = co_await characteristic.WriteClientCharacteristicConfigurationDescriptorAsync(
            GattClientCharacteristicConfigurationDescriptorValue::Notify);
        self->RequireCurrent(id);
        Log("WriteClientCharacteristicConfigurationDescriptorAsync(" +
            std::to_string(4 + index) + "): status=" + Status(subscribed));
        if (subscribed != GattCommunicationStatus::Success) {
          throw hresult_error(E_FAIL);
        }
      }
      step = "ReadValueAsync(info)";
      const auto read = co_await info.ReadValueAsync(BluetoothCacheMode::Uncached);
      self->RequireCurrent(id);
      Log("ReadValueAsync(info): status=" + Status(read.Status()));
      if (read.Status() != GattCommunicationStatus::Success) {
        throw hresult_error(E_FAIL);
      }
      session->connection_changed = session->device.ConnectionStatusChanged(
          auto_revoke, [weak, id](const auto& device, const auto&) {
            try {
              if (device.ConnectionStatus() != BluetoothConnectionStatus::Disconnected) return;
              if (const auto client = weak.lock()) {
                client->Post([id](Client& target) {
                  if (id != target.connection_id_ || !target.session_) return;
                  target.Disconnect();
                  target.Emit("disconnected", Value());
                });
              }
            } catch (const hresult_error& ex) {
              Log("ConnectionStatusChanged callback failed: HRESULT=" + Hex(ex.code()));
            }
          });
      const auto connection_status = session->device.ConnectionStatus();
      Log("ConnectionStatus after GATT setup: " +
          std::to_string(static_cast<int>(connection_status)));
      const auto text = Text(read.Value());
      self->session_ = std::move(session);
      reply->Success(Value(text));
    } catch (const hresult_error& ex) {
      const auto detail = "Connect failed at " + step + ": HRESULT=" + Hex(ex.code());
      Log(detail);
      if (!self->closed_) reply->Error("ble_connection_failed", detail);
    }
  }

  static fire_and_forget Write(std::shared_ptr<Client> self, Reply reply,
                               GattCharacteristic command, std::string payload,
                               uint64_t id) {
    std::string step = "prepare payload";
    try {
      DataWriter writer;
      writer.WriteString(to_hstring(payload));
      const auto can_write = (command.CharacteristicProperties() &
                              GattCharacteristicProperties::Write) != GattCharacteristicProperties::None;
      step = "WriteValueAsync";
      const auto status = co_await command.WriteValueAsync(
          writer.DetachBuffer(), can_write ? GattWriteOption::WriteWithResponse
                                           : GattWriteOption::WriteWithoutResponse);
      self->RequireCurrent(id);
      Log("WriteValueAsync: status=" + Status(status));
      if (status != GattCommunicationStatus::Success) {
        throw hresult_error(E_FAIL);
      }
      reply->Success();
    } catch (const hresult_error& ex) {
      const auto detail = "Write failed at " + step + ": HRESULT=" + Hex(ex.code());
      Log(detail);
      if (!self->closed_) reply->Error("ble_write_failed", detail);
    }
  }

  bool closed_ = false;
  std::mutex queue_mutex_;
  HWND window_;
  std::queue<std::function<void(Client&)>> queue_;
  flutter::MethodChannel<Value> channel_;
  uint64_t scan_id_ = 0;
  uint64_t connection_id_ = 0;
  BluetoothLEAdvertisementWatcher watcher_{nullptr};
  BluetoothLEAdvertisementWatcher::Received_revoker received_;
  BluetoothLEAdvertisementWatcher::Stopped_revoker stopped_;
  std::map<std::string, std::pair<uint64_t, BluetoothAddressType>> addresses_;
  std::unique_ptr<Session> session_;
};

BleProvisioning::BleProvisioning(HWND window, flutter::BinaryMessenger* messenger)
    : client_(std::make_shared<Client>(window, messenger)) {
  client_->Register();
}

BleProvisioning::~BleProvisioning() { client_->Close(); }

void BleProvisioning::Dispatch() { client_->Dispatch(); }
