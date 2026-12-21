#include "flutter_window.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <ole2.h>
#include <optional>
#include <shellapi.h>
#include <atomic>
#include <functional>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"
#include "single_instance.h"
#include "image_clipboard.h"
#include "window_messages.h"

namespace {

using namespace lilygobox::messages;

constexpr DWORD kDwmCornerPreference = 33;
constexpr DWORD kDwmCornerDefault = 0;
constexpr DWORD kDwmCornerDoNotRound = 1;
constexpr DWORD kDwmBorderColor = 34;
constexpr COLORREF kDwmBorderColorNone = 0xFFFFFFFE;
constexpr UINT_PTR kOuterResizeFilterSubclassId = 0x4C474252;

bool IsSystemSnapped(HWND window) {
  using IsArranged = BOOL(WINAPI*)(HWND);
  const auto is_arranged = reinterpret_cast<IsArranged>(
      GetProcAddress(GetModuleHandleW(L"user32.dll"), "IsWindowArranged"));
  return is_arranged != nullptr && is_arranged(window) != FALSE;
}

void SyncSnappedFrame(HWND window, bool opaque) {
  if (!window) return;
  const DWORD corner = opaque ? kDwmCornerDoNotRound : kDwmCornerDefault;
  DwmSetWindowAttribute(window, kDwmCornerPreference, &corner, sizeof(corner));
  SetWindowPos(window, nullptr, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                   SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

LRESULT CALLBACK OuterResizeFilterProc(HWND hwnd, UINT message, WPARAM wparam,
                                       LPARAM lparam, UINT_PTR subclass_id,
                                       DWORD_PTR) {
  if (message == WM_NCHITTEST && !IsSystemSnapped(hwnd)) {
    const LRESULT hit = DefSubclassProc(hwnd, message, wparam, lparam);
    if (hit >= HTSIZEFIRST && hit <= HTSIZELAST) {
      return HTCLIENT;
    }
    return hit;
  }
  if (message == WM_NCDESTROY) {
    RemoveWindowSubclass(hwnd, OuterResizeFilterProc, subclass_id);
  }
  return DefSubclassProc(hwnd, message, wparam, lparam);
}

void EnsureOuterResizeFiltered(HWND hwnd) {
  if (!hwnd) return;
  // 先移除再重挂，保证在 cnativeapi 安装子类后仍位于命中链最前面。
  RemoveWindowSubclass(hwnd, OuterResizeFilterProc,
                       kOuterResizeFilterSubclassId);
  SetWindowSubclass(hwnd, OuterResizeFilterProc, kOuterResizeFilterSubclassId,
                    0);
}

class FileDropTarget final : public IDropTarget {
 public:
  using HoverCallback = std::function<void(bool, double, double)>;
  using DropCallback = std::function<void(flutter::EncodableList)>;

  FileDropTarget(HWND target_hwnd, HoverCallback on_hover, DropCallback on_drop)
      : target_hwnd_(target_hwnd),
        on_hover_(std::move(on_hover)),
        on_drop_(std::move(on_drop)) {}

  ULONG STDMETHODCALLTYPE AddRef() override { return ++ref_count_; }

  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG next = --ref_count_;
    if (next == 0) delete this;
    return next;
  }

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void** object) override {
    if (object == nullptr) return E_POINTER;
    if (riid == IID_IUnknown || riid == IID_IDropTarget) {
      *object = static_cast<IDropTarget*>(this);
      AddRef();
      return S_OK;
    }
    *object = nullptr;
    return E_NOINTERFACE;
  }

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data, DWORD, POINTL pt,
                                      DWORD* effect) override {
    FORMATETC fmt{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
    has_files_ = data != nullptr && data->QueryGetData(&fmt) == S_OK;
    if (effect != nullptr) {
      *effect = has_files_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    }
    if (has_files_) NotifyHover(true, pt);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL pt, DWORD* effect) override {
    if (effect != nullptr) {
      *effect = has_files_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    }
    if (has_files_) NotifyHover(true, pt);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    has_files_ = false;
    if (on_hover_) on_hover_(false, 0.0, 0.0);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data, DWORD, POINTL,
                                 DWORD* effect) override {
    const bool accepted = has_files_ && data != nullptr;
    has_files_ = false;
    flutter::EncodableList paths;
    if (accepted) {
      FORMATETC fmt{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
      STGMEDIUM medium{};
      if (SUCCEEDED(data->GetData(&fmt, &medium))) {
        const auto drop = static_cast<HDROP>(GlobalLock(medium.hGlobal));
        if (drop != nullptr) {
          const UINT count = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
          paths.reserve(count);
          for (UINT i = 0; i < count; ++i) {
            const UINT length = DragQueryFileW(drop, i, nullptr, 0);
            if (length == 0) continue;
            std::wstring wide(length + 1, L'\0');
            const UINT copied = DragQueryFileW(drop, i, wide.data(), length + 1);
            if (copied == 0) continue;
            wide.resize(copied);
            const int utf8_len = WideCharToMultiByte(
                CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                nullptr, 0, nullptr, nullptr);
            if (utf8_len <= 0) continue;
            std::string utf8(utf8_len, '\0');
            WideCharToMultiByte(
                CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                utf8.data(), utf8_len, nullptr, nullptr);
            paths.emplace_back(utf8);
          }
          GlobalUnlock(medium.hGlobal);
        }
        ReleaseStgMedium(&medium);
      }
    }
    if (effect != nullptr) {
      *effect = paths.empty() ? DROPEFFECT_NONE : DROPEFFECT_COPY;
    }
    if (!paths.empty() && on_drop_) {
      on_drop_(std::move(paths));
    } else if (on_hover_) {
      on_hover_(false, 0.0, 0.0);
    }
    return S_OK;
  }

 private:
  void NotifyHover(bool active, POINTL pt) const {
    if (!on_hover_ || !IsWindow(target_hwnd_)) return;
    POINT client{pt.x, pt.y};
    ScreenToClient(target_hwnd_, &client);
    on_hover_(active, static_cast<double>(client.x),
              static_cast<double>(client.y));
  }

  HWND target_hwnd_ = nullptr;
  HoverCallback on_hover_;
  DropCallback on_drop_;
  std::atomic<ULONG> ref_count_{1};
  bool has_files_ = false;
};

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  destroying_ = false;
  cleanup_done_ = false;
  close_after_reader_ = false;
  destroy_after_reader_ = false;
  startup_show_pending_ = true;
  const BOOL cloak = TRUE;
  startup_cloaked_ = SUCCEEDED(DwmSetWindowAttribute(
      GetHandle(), DWMWA_CLOAK, &cloak, sizeof(cloak)));
  DwmSetWindowAttribute(GetHandle(), kDwmBorderColor, &kDwmBorderColorNone,
                        sizeof(kDwmBorderColorNone));
  EnsureOuterResizeFiltered(GetHandle());
  layout_notification_pending_ = false;
  interactive_move_ = false;
  interactive_resize_ = false;
  snapped_before_interaction_ = false;

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  ble_provisioning_ = std::make_unique<BleProvisioning>(
      GetHandle(), flutter_controller_->engine()->messenger());
  reader_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "lilygobox/reader_mode",
      &flutter::StandardMethodCodec::GetInstance());
  reader_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* args = std::get_if<flutter::EncodableList>(call.arguments());
    if (call.method_name() == "start" && args && args->size() == 4) {
      const auto* session = std::get_if<int32_t>(&(*args)[0]);
      const auto* horizontal = std::get_if<bool>(&(*args)[1]);
      const auto* anchor_x = std::get_if<int32_t>(&(*args)[2]);
      const auto* anchor_y = std::get_if<int32_t>(&(*args)[3]);
      const bool accepted = session && horizontal && anchor_x && anchor_y &&
          reader_mode_.Start(GetHandle(), flutter_controller_->view()->GetNativeWindow(),
                             *session, *horizontal, {*anchor_x, *anchor_y});
      result->Success(flutter::EncodableValue(accepted));
    } else if (const auto* session = std::get_if<int32_t>(call.arguments())) {
      if (call.method_name() == "take" && reader_mode_.active(*session)) {
        result->Success(flutter::EncodableValue(reader_mode_.Take()));
      } else if (call.method_name() == "stop") {
        reader_mode_.Stop(*session);
        result->Success();
      } else {
        result->Success();
      }
    } else {
      result->NotImplemented();
    }
  });
  // runner 拥有主 HWND，直接同步激活状态，不依赖包装窗口的全局焦点事件。
  focus_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "lilygobox/window_focus",
          &flutter::StandardMethodCodec::GetInstance());
  focus_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "isPhysicalShiftDown") {
      result->Success(flutter::EncodableValue(GetAsyncKeyState(VK_SHIFT) < 0));
      return;
    } else if (call.method_name() == "focus") {
      SetForegroundWindow(GetHandle());
      if (GetForegroundWindow() == GetHandle()) {
        SetFocus(flutter_controller_->view()->GetNativeWindow());
      }
      // 已处于前台时不会再收到 WM_ACTIVATE，也要校正启动阶段的界面状态。
      focus_channel_->InvokeMethod("focusChanged",
          std::make_unique<flutter::EncodableValue>(
              GetForegroundWindow() == GetHandle()));
    } else if (call.method_name() != "isFocused") {
      result->NotImplemented();
      return;
    }
    result->Success(flutter::EncodableValue(
        GetForegroundWindow() == GetHandle()));
  });
  image_clipboard_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "lilygobox/image_clipboard",
          &flutter::StandardMethodCodec::GetInstance());
  image_clipboard_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "readImage") {
          ReadClipboardImage(GetHandle(), std::move(result));
        } else if (call.method_name() == "writeImage") {
          WriteClipboardImage(GetHandle(), call.arguments(), std::move(result));
        } else {
          result->NotImplemented();
        }
      });
  layout_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "lilygobox/window_layout",
          &flutter::StandardMethodCodec::GetInstance());
  layout_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "getWindowHandle") {
          // Dart 热重启前后，此 HWND 始终由 runner 持有，不应依赖
          // 仅作用于调用线程的 GetActiveWindow()。
          result->Success(flutter::EncodableValue(
              static_cast<int64_t>(reinterpret_cast<intptr_t>(GetHandle()))));
          return;
        }
        if (call.method_name() == "toggleMaximize") {
          // Windows 执行窗口动画或调整大小时，避免 nativeapi 的
          // ShowWindow 调用同步阻塞 Dart isolate。
          if (PostMessageW(GetHandle(), kToggleMaximizeMessage, 0, 0)) {
            result->Success();
          } else {
            result->Error("window_action_failed", "Unable to queue window action");
          }
          return;
        }
        if (call.method_name() == "syncFrame") {
          const auto* opaque = std::get_if<bool>(call.arguments());
          if (!opaque) {
            result->Error("invalid_args", "Expected bool for syncFrame");
            return;
          }
          SyncSnappedFrame(GetHandle(), *opaque);
          result->Success();
          return;
        }
        if (call.method_name() != "isSnapped") {
          result->NotImplemented();
          return;
        }
        // 直接读取系统贴靠状态，避免用坐标猜测而误判普通靠边窗口。
        result->Success(flutter::EncodableValue(
            interactive_move_
                ? interactive_resize_ && snapped_before_interaction_
                : IsSystemSnapped(GetHandle())));
      });
  tray_ = std::make_unique<TrayIcon>(GetHandle(), flutter_controller_->engine()->messenger(), project_);
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  const HWND owner = GetHandle();
  flutter_controller_->engine()->SetNextFrameCallback([owner]() {
    // 只把首帧通知投递回窗口线程，避免异步回调持有已销毁的 FlutterWindow。
    if (IsWindow(owner)) PostMessageW(owner, kShowAfterFirstFrame, 0, 0);
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  if (startup_cloaked_) ShowWindow(owner, SW_SHOWNOACTIVATE);

  SetPropW(GetHandle(), lilygobox::kWindowMarker,
           reinterpret_cast<HANDLE>(1));
  if (flutter_controller_ && flutter_controller_->view()) {
    const HWND view_hwnd = flutter_controller_->view()->GetNativeWindow();
    OleInitialize(nullptr);
    auto* target = new FileDropTarget(
        view_hwnd,
        [this](bool active, double x, double y) {
          if (!image_clipboard_channel_) return;
          image_clipboard_channel_->InvokeMethod(
              "dragHover",
              std::make_unique<flutter::EncodableValue>(flutter::EncodableList{
                  flutter::EncodableValue(active),
                  flutter::EncodableValue(x),
                  flutter::EncodableValue(y),
              }));
        },
        [this](flutter::EncodableList paths) {
          if (!image_clipboard_channel_) return;
          image_clipboard_channel_->InvokeMethod(
              "filesDropped",
              std::make_unique<flutter::EncodableValue>(std::move(paths)));
        });
    if (SUCCEEDED(RegisterDragDrop(view_hwnd, target))) {
      drop_target_hwnd_ = view_hwnd;
    }
    target->Release();
  }

  return true;
}

void FlutterWindow::OnDestroy() {
  if (cleanup_done_) return;
  destroying_ = true;
  if (reader_mode_.running()) {
    destroy_after_reader_ = true;
    reader_mode_.Stop(0);
    return;
  }
  reader_mode_.Stop(0);
  CleanupAfterReader();
}

void FlutterWindow::CleanupAfterReader() {
  if (cleanup_done_) return;
  cleanup_done_ = true;
  reader_channel_.reset();
  if (drop_target_hwnd_ != nullptr) {
    RevokeDragDrop(drop_target_hwnd_);
    drop_target_hwnd_ = nullptr;
  }
  RemovePropW(GetHandle(), lilygobox::kWindowMarker);
  tray_.reset();
  focus_channel_.reset();
  layout_channel_.reset();
  image_clipboard_channel_.reset();
  ble_provisioning_.reset();
  flutter_controller_.reset();
  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == kBleDispatch) {
    if (ble_provisioning_) ble_provisioning_->Dispatch();
    return 0;
  }
  if (message == kBeginReaderMode) {
    reader_mode_.Run(static_cast<int>(wparam));
    if (destroy_after_reader_) {
      destroy_after_reader_ = false;
      CleanupAfterReader();
    } else if (close_after_reader_) {
      close_after_reader_ = false;
      PostMessageW(hwnd, WM_CLOSE, 0, 0);
    }
    return 0;
  }
  if (message == kShowAfterFirstFrame) {
    if (startup_show_pending_ && !destroying_ && GetHandle() == hwnd &&
        flutter_controller_ && flutter_controller_->view()) {
      startup_show_pending_ = false;
      // 首帧到达时窗口才真正显示，显示后再激活，确保启动窗口取得前台焦点。
      if (startup_cloaked_) {
        const BOOL cloak = FALSE;
        DwmSetWindowAttribute(hwnd, DWMWA_CLOAK, &cloak, sizeof(cloak));
        startup_cloaked_ = false;
      }
      if (!IsWindowVisible(hwnd)) Show();
      SetForegroundWindow(hwnd);
      SetFocus(flutter_controller_->view()->GetNativeWindow());
    }
    return 0;
  }
  // Let Win32Window clear its handle and post the quit message even when a
  // prior Destroy() call already marked the object as tearing down.
  if (message == WM_DESTROY) {
    return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
  }
  // WM_NCDESTROY is delivered after WM_DESTROY.  Keep the Flutter controller
  // alive until the message loop has unwound, but never forward teardown
  // messages to an engine whose native view is already being destroyed.
  if (destroying_) return DefWindowProcW(hwnd, message, wparam, lparam);
  if (message == WM_CLOSE &&
      (reader_mode_.running() || reader_mode_.hasSession())) {
    close_after_reader_ = true;
    reader_mode_.Stop(0);
    return 0;
  }
  if ((message == WM_ACTIVATE && LOWORD(wparam) == WA_INACTIVE) ||
      message == WM_CLOSE || message == WM_CANCELMODE) {
    reader_mode_.Stop(0);
  }
  if (message == WM_ACTIVATE && focus_channel_) {
    focus_channel_->InvokeMethod("focusChanged",
        std::make_unique<flutter::EncodableValue>(
            LOWORD(wparam) != WA_INACTIVE));
  }
  // IFileDialog 会禁用所属窗口，禁用时即使 lParam=-1，DefWindowProc
  // 仍可能在 WM_NCACTIVATE 时绘制经典标题栏，而本应用使用全自定义边框。
  // 保留 WS_CAPTION 以支持 Windows 贴靠，但不让系统绘制标题栏。
  if (message == WM_NCACTIVATE) return TRUE;
  if (message == WM_NCPAINT || message == 0x00AE || message == 0x00AF) return 0;

  // 拖动中的贴靠预览保留普通外框，松开鼠标提交贴靠后再切换铺满外观。
  if (message == WM_ENTERSIZEMOVE) {
    interactive_move_ = true;
    snapped_before_interaction_ = IsSystemSnapped(hwnd);
    // 尚未收到移动或缩放消息时保留原外观，避免仅按住边缘就闪回圆角。
    interactive_resize_ = true;
  } else if (message == WM_MOVING) {
    interactive_resize_ = false;
  } else if (message == WM_SIZING) {
    interactive_resize_ = true;
  } else if (message == WM_EXITSIZEMOVE) {
    interactive_move_ = false;
    interactive_resize_ = false;
  }
  if (message == kToggleMaximizeMessage) {
    // 每个排队操作执行时读取实际状态，确保快速点击时仍能正确切换，
    // 无需等待 nativeapi 的异步状态事件。
    ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
    return 0;
  }
  if (message == WM_STYLECHANGED) {
    EnsureOuterResizeFiltered(hwnd);
  }
  // 贴靠状态在最后一次移动或尺寸通知后才提交，因此在下一轮消息中
  // 读取并通知 Flutter，即使之后没有再次触发尺寸变化。
  if (message == kLayoutChangedMessage) {
    EnsureOuterResizeFiltered(hwnd);
    layout_notification_pending_ = false;
    if (layout_channel_) {
      layout_channel_->InvokeMethod(
          "layoutChanged", std::make_unique<flutter::EncodableValue>(
              interactive_move_
                  ? interactive_resize_ && snapped_before_interaction_
                  : IsSystemSnapped(hwnd)));
    }
    return 0;
  }
  if (layout_channel_ && !layout_notification_pending_ &&
      (message == WM_EXITSIZEMOVE || message == WM_SIZE ||
       message == WM_MOVE)) {
    layout_notification_pending_ =
        PostMessageW(hwnd, kLayoutChangedMessage, 0, 0) != FALSE;
  }
  // 已有窗口响应重复启动：从托盘显示或恢复最小化，并保留最大化状态。
  if (message == lilygobox::ActivateWindowMessage()) {
    if (startup_show_pending_) return 0;
    ShowWindow(hwnd, IsIconic(hwnd) ? SW_RESTORE : SW_SHOW);
    SetForegroundWindow(hwnd);
    return 0;
  }
  // 安装器或卸载器请求安全退出：经由托盘同款退出通道完成保存与清理，不强杀进程。
  if (message == lilygobox::ExitApplicationMessage()) {
    if (!destroying_ && tray_) tray_->RequestExit();
    return 0;
  }
  if (tray_ && tray_->HandleMessage(message, wparam, lparam)) return 0;
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_) flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
