// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

// What the app asks of Windows itself: to read printed words in a picture, on this computer, and to show a notice.
// A part of its own, because Flutter's part of the program is built without exceptions and this one needs them.
#include "words.h"

#include <windows.h>
#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Globalization.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.Ocr.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.UI.Notifications.h>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <string>
#include <vector>

using namespace winrt;
using namespace winrt::Windows::Graphics::Imaging;
using namespace winrt::Windows::Media::Ocr;
using namespace winrt::Windows::Storage::Streams;
using namespace winrt::Windows::UI::Notifications;

namespace {

struct Line {
  double left, mid, high;
  std::wstring text;
};

// Row by row from the top, and in each row from left to right.
std::string Read(const uint8_t* data, size_t size) {
  InMemoryRandomAccessStream stream;
  DataWriter writer(stream);
  writer.WriteBytes(array_view<const uint8_t>(data, data + size));
  writer.StoreAsync().get();
  writer.DetachStream();
  stream.Seek(0);
  auto decoder = BitmapDecoder::CreateAsync(stream).get();
  BitmapTransform turn;
  const double most = OcrEngine::MaxImageDimension(), side = (std::max)(decoder.PixelWidth(), decoder.PixelHeight());
  if (side > most) {
    turn.ScaledWidth(static_cast<uint32_t>(decoder.PixelWidth() * most / side));
    turn.ScaledHeight(static_cast<uint32_t>(decoder.PixelHeight() * most / side));
    turn.InterpolationMode(BitmapInterpolationMode::Fant);
  }
  auto picture = decoder.GetSoftwareBitmapAsync(BitmapPixelFormat::Bgra8, BitmapAlphaMode::Premultiplied, turn,
      ExifOrientationMode::RespectExifOrientation, ColorManagementMode::DoNotColorManage).get();
  OcrEngine engine = OcrEngine::TryCreateFromLanguage(winrt::Windows::Globalization::Language(L"en-US"));
  if (!engine) engine = OcrEngine::TryCreateFromUserProfileLanguages();
  if (!engine) return "";
  std::vector<Line> lines;
  for (auto const& l : engine.RecognizeAsync(picture).get().Lines()) {
    double x0 = 1e9, y0 = 1e9, y1 = 0;
    for (auto const& w : l.Words()) {
      auto r = w.BoundingRect();
      x0 = (std::min)(x0, double(r.X));
      y0 = (std::min)(y0, double(r.Y));
      y1 = (std::max)(y1, double(r.Y) + r.Height);
    }
    lines.push_back({x0, (y0 + y1) / 2, y1 - y0, std::wstring(l.Text())});
  }
  std::sort(lines.begin(), lines.end(), [](Line const& a, Line const& b) { return a.mid < b.mid; });
  std::wstring out;
  for (size_t i = 0; i < lines.size();) {
    size_t n = i + 1;
    while (n < lines.size() && std::abs(lines[n].mid - lines[i].mid) < (std::min)(lines[n].high, lines[i].high) * 0.5) n++;
    std::sort(lines.begin() + i, lines.begin() + n, [](Line const& a, Line const& b) { return a.left < b.left; });
    for (size_t k = i; k < n; k++) out += (k > i ? L"  " : L"") + lines[k].text;
    out += L"\n";
    i = n;
  }
  return to_string(out);
}

constexpr wchar_t kId[] = L"today.knowingjesus.PilgrimWings";

}  // namespace

char* KjtWords(const uint8_t* data, size_t size) {
  std::string s;
  try {
    init_apartment();
    s = Read(data, size);
  } catch (...) {
    // No words then; the app says so.
  }
  char* out = static_cast<char*>(std::malloc(s.size() + 1));
  if (out) std::memcpy(out, s.c_str(), s.size() + 1);
  return out;
}

void KjtNotice(const wchar_t* title, const wchar_t* body) {
  try {
    // Windows wants to know whose notice it is; only for this person, no rights needed.
    HKEY key;
    if (RegCreateKeyExW(HKEY_CURRENT_USER, L"Software\\Classes\\AppUserModelId\\today.knowingjesus.PilgrimWings", 0, nullptr, 0, KEY_SET_VALUE, nullptr, &key, nullptr) == ERROR_SUCCESS) {
      const wchar_t name[] = L"KJT PilgrimWings";
      RegSetValueExW(key, L"DisplayName", 0, REG_SZ, reinterpret_cast<const BYTE*>(name), sizeof(name));
      RegCloseKey(key);
    }
    auto xml = ToastNotificationManager::GetTemplateContent(ToastTemplateType::ToastText02);
    auto l = xml.GetElementsByTagName(L"text");
    l.Item(0).AppendChild(xml.CreateTextNode(title));
    l.Item(1).AppendChild(xml.CreateTextNode(body));
    ToastNotificationManager::CreateToastNotifier(kId).Show(ToastNotification(xml));
  } catch (...) {
    // The alert is also shown inside the app.
  }
}
