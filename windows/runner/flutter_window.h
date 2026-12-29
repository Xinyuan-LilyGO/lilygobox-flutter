#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/encodable_value.h>

#include <memory>

#include "ble_provisioning.h"
#include "win32_window.h"
#include "reader_mode.h"
#include "tray_icon.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void CleanupAfterReader();

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<BleProvisioning> ble_provisioning_;
  std::unique_ptr<TrayIcon> tray_;
  ReaderMode reader_mode_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> reader_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> layout_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> window_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> focus_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> image_clipboard_channel_;
  HWND drop_target_hwnd_ = nullptr;
  bool destroying_ = false;
  bool cleanup_done_ = false;
  bool close_after_reader_ = false;
  bool destroy_after_reader_ = false;
  bool startup_show_pending_ = false;
  bool startup_cloaked_ = false;
  bool layout_notification_pending_ = false;
  bool interactive_move_ = false;
  bool interactive_resize_ = false;
  bool snapped_before_interaction_ = false;
  bool snapped_shadow_synced_ = false;
  bool pending_shadow_refresh_ = false;
  bool frameless_ = false;
  bool has_shadow_ = true;
  bool intercept_close_ = false;
  bool allow_native_close_ = false;
  int min_width_logical_ = 0;
  int min_height_logical_ = 0;
  bool was_maximized_ = false;
  bool was_minimized_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
