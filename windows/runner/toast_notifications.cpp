#include "toast_notifications.h"

#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Notifications.h>

#include <cstdint>
#include <cstdio>
#include <map>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

#include "window_messages.h"

namespace {
using namespace winrt::Windows::Data::Xml::Dom;
using namespace winrt::Windows::UI::Notifications;
using lilygobox::messages::kToastActivatedMessage;

constexpr wchar_t kToastGroup[] = L"chat";
constexpr char kLaunchPrefix[] = "chat:";
constexpr wchar_t kRegistryBase[] =
    L"Software\\Classes\\AppUserModelId\\LILYGO.LilygoBox";

std::wstring Utf8ToWide(const std::string& input) {
  if (input.empty()) return {};
  const int length = MultiByteToWideChar(
      CP_UTF8, 0, input.data(), static_cast<int>(input.size()), nullptr, 0);
  if (length <= 0) return {};
  std::wstring output(static_cast<size_t>(length), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, input.data(), static_cast<int>(input.size()),
                      output.data(), length);
  return output;
}

std::string WideToUtf8(const std::wstring& input) {
  if (input.empty()) return {};
  const int length = WideCharToMultiByte(
      CP_UTF8, 0, input.data(), static_cast<int>(input.size()), nullptr, 0,
      nullptr, nullptr);
  if (length <= 0) return {};
  std::string output(static_cast<size_t>(length), '\0');
  WideCharToMultiByte(CP_UTF8, 0, input.data(), static_cast<int>(input.size()),
                      output.data(), length, nullptr, nullptr);
  return output;
}

std::wstring EscapeXml(const std::wstring& input) {
  std::wstring out;
  out.reserve(input.size());
  for (wchar_t ch : input) {
    if (ch < 0x20 && ch != L'\t' && ch != L'\n' && ch != L'\r') continue;
    switch (ch) {
      case L'&':
        out += L"&amp;";
        break;
      case L'<':
        out += L"&lt;";
        break;
      case L'>':
        out += L"&gt;";
        break;
      case L'"':
        out += L"&quot;";
        break;
      case L'\'':
        out += L"&apos;";
        break;
      default:
        out += ch;
        break;
    }
  }
  return out;
}

// Windows ToastNotification Tag 上限为 64 个字符；超长或含异常字符时用稳定哈希替代。
std::wstring MakeToastTag(const std::string& raw_tag) {
  if (raw_tag.empty()) return L"general";
  bool safe = raw_tag.size() <= 64;
  if (safe) {
    for (unsigned char ch : raw_tag) {
      const bool ok = (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
                      (ch >= '0' && ch <= '9') || ch == '-' || ch == '_' ||
                      ch == '.';
      if (!ok) {
        safe = false;
        break;
      }
    }
  }
  if (safe) return Utf8ToWide(raw_tag);

  uint64_t hash = 14695981039346656037ULL;
  for (unsigned char ch : raw_tag) {
    hash ^= static_cast<uint64_t>(ch);
    hash *= 1099511628211ULL;
  }
  wchar_t buffer[32]{};
  swprintf_s(buffer, L"h-%016llx", static_cast<unsigned long long>(hash));
  return buffer;
}

std::wstring GetBundledIconPath() {
  wchar_t executable[32768]{};
  const DWORD length = GetModuleFileNameW(nullptr, executable, 32768);
  if (length == 0 || length >= 32768) return {};
  std::wstring dir(executable, length);
  const size_t slash = dir.find_last_of(L"\\/");
  if (slash == std::wstring::npos) return {};
  dir.resize(slash);
  const std::wstring icon_path = dir + L"\\toast_icon.png";
  const DWORD attributes = GetFileAttributesW(icon_path.c_str());
  if (attributes == INVALID_FILE_ATTRIBUTES ||
      (attributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    return {};
  }
  return icon_path;
}

void WriteRegString(HKEY key, const wchar_t* name, const std::wstring& value) {
  const DWORD byte_count =
      static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t));
  RegSetValueExW(key, name, 0, REG_SZ,
                 reinterpret_cast<const BYTE*>(value.c_str()), byte_count);
}

void EnsureToastRegistration() {
  HKEY key = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, kRegistryBase, 0, nullptr,
                      REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, nullptr, &key,
                      nullptr) != ERROR_SUCCESS) {
    return;
  }
  WriteRegString(key, L"DisplayName", L"LilygoBox");
  const auto icon_path = GetBundledIconPath();
  if (!icon_path.empty()) {
    WriteRegString(key, L"IconUri", icon_path);
    WriteRegString(key, L"IconBackgroundColor", L"00000000");
  }
  RegCloseKey(key);
}

std::string ExtractSessionTag(const winrt::hstring& raw_args) {
  std::string args = WideToUtf8(std::wstring(raw_args));
  const size_t prefix_len = sizeof(kLaunchPrefix) - 1;
  if (args.rfind(kLaunchPrefix, 0) == 0) {
    return args.substr(prefix_len);
  }
  return args;
}
}  // namespace

struct ToastNotificationHost::State {
  explicit State(HWND window) : owner(window) {}

  std::mutex mutex;
  HWND owner = nullptr;
  bool registered = false;
  std::optional<ToastNotifier> notifier;
  std::vector<std::string> pending_clicks;
  std::map<std::wstring, ToastNotification> active_toasts;
};

ToastNotificationHost::ToastNotificationHost(HWND owner)
    : state_(std::make_shared<State>(owner)) {}

ToastNotificationHost::~ToastNotificationHost() {
  std::lock_guard<std::mutex> lock(state_->mutex);
  state_->owner = nullptr;
  state_->active_toasts.clear();
  state_->notifier.reset();
}

bool ToastNotificationHost::Show(const std::string& title,
                                 const std::string& body,
                                 const std::string& tag) {
  try {
    ToastNotifier notifier{nullptr};
    {
      std::lock_guard<std::mutex> lock(state_->mutex);
      if (!state_->registered) {
        EnsureToastRegistration();
        state_->registered = true;
      }
      if (!state_->notifier.has_value()) {
        state_->notifier =
            ToastNotificationManager::CreateToastNotifier(kAppUserModelId);
      }
      notifier = *state_->notifier;
    }

    const std::wstring wide_title =
        EscapeXml(Utf8ToWide(title.empty() ? "LilygoBox" : title));
    const std::wstring wide_body = EscapeXml(Utf8ToWide(body));
    const std::wstring launch =
        EscapeXml(Utf8ToWide(std::string(kLaunchPrefix) + tag));
    const std::wstring xml_text =
        L"<toast launch=\"" + launch +
        L"\"><visual><binding template=\"ToastGeneric\"><text>" + wide_title +
        L"</text><text>" + wide_body +
        L"</text></binding></visual></toast>";

    XmlDocument doc;
    doc.LoadXml(xml_text);
    ToastNotification toast(doc);

    const std::wstring toast_tag = MakeToastTag(tag);
    toast.Tag(toast_tag);
    toast.Group(kToastGroup);

    std::weak_ptr<State> weak_state = state_;
    toast.Activated(
        [weak_state, fallback_tag = tag](
            const ToastNotification&,
            const winrt::Windows::Foundation::IInspectable& raw_args) {
          auto state = weak_state.lock();
          if (!state) return;
          std::string session_tag = fallback_tag;
          if (auto args = raw_args.try_as<ToastActivatedEventArgs>()) {
            const auto parsed = ExtractSessionTag(args.Arguments());
            if (!parsed.empty()) session_tag = parsed;
          }
          HWND target = nullptr;
          {
            std::lock_guard<std::mutex> lock(state->mutex);
            if (!state->owner) return;
            state->pending_clicks.push_back(std::move(session_tag));
            target = state->owner;
          }
          PostMessageW(target, kToastActivatedMessage, 0, 0);
        });

    {
      std::lock_guard<std::mutex> lock(state_->mutex);
      state_->active_toasts.insert_or_assign(toast_tag, toast);
    }
    notifier.Show(toast);
    return true;
  } catch (const winrt::hresult_error& error) {
    OutputDebugStringW((L"LilygoBox toast failed: " +
                        std::wstring(error.message().c_str()) + L"\n")
                           .c_str());
    return false;
  } catch (...) {
    OutputDebugStringW(L"LilygoBox toast failed with unknown error.\n");
    return false;
  }
}

void ToastNotificationHost::Remove(const std::string& tag) {
  try {
    const std::wstring toast_tag = MakeToastTag(tag);
    {
      std::lock_guard<std::mutex> lock(state_->mutex);
      state_->active_toasts.erase(toast_tag);
    }
    ToastNotificationManager::History().Remove(toast_tag, kToastGroup,
                                               kAppUserModelId);
  } catch (...) {
    // 忽略移除失败（例如尚未注册或系统策略禁用通知）。
  }
}

std::vector<std::string> ToastNotificationHost::TakePendingClicks() {
  std::lock_guard<std::mutex> lock(state_->mutex);
  std::vector<std::string> clicks;
  clicks.swap(state_->pending_clicks);
  return clicks;
}
