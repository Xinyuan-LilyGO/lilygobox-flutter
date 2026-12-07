#ifndef RUNNER_BLE_PROVISIONING_H_
#define RUNNER_BLE_PROVISIONING_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

#include <memory>

class BleProvisioning {
 public:
  BleProvisioning(HWND window, flutter::BinaryMessenger* messenger);
  ~BleProvisioning();

  void Dispatch();

 private:
  class Client;
  std::shared_ptr<Client> client_;
};

#endif
