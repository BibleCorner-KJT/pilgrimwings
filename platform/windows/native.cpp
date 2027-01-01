// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

#include "native.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shobjidl_core.h>

#include <cstdlib>
#include <memory>
#include <string>
#include <thread>
#include <vector>

#include "words.h"

namespace {

using Value = flutter::EncodableValue;
using Result = flutter::MethodResult<Value>;

struct Answer {
  std::unique_ptr<Result> to;
  std::string words;
};

std::unique_ptr<flutter::MethodChannel<Value>> channel;

std::wstring Wide(const std::string& s) {
  const int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), nullptr, 0);
  std::wstring w(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), w.data(), n);
  return w;
}

template <typename T>
T Get(const Value* args, const char* name) {
  if (const auto* m = args ? std::get_if<flutter::EncodableMap>(args) : nullptr) {
    const auto i = m->find(Value(name));
    if (i != m->end()) {
      if (const auto* v = std::get_if<T>(&i->second)) return *v;
    }
  }
  return T();
}

}  // namespace

void StartNative(flutter::BinaryMessenger* messenger, HWND window) {
  channel = std::make_unique<flutter::MethodChannel<Value>>(messenger, "safe_travels/native", &flutter::StandardMethodCodec::GetInstance());
  channel->SetMethodCallHandler([window](const flutter::MethodCall<Value>& call, std::unique_ptr<Result> result) {
    const Value* a = call.arguments();
    if (call.method_name() == "words") {
      auto picture = Get<std::vector<uint8_t>>(a, "png");
      auto* answer = new Answer{std::move(result), ""};
      std::thread([picture = std::move(picture), answer, window] {
        if (char* s = KjtWords(picture.data(), picture.size())) {
          answer->words = s;
          std::free(s);
        }
        // Flutter wants its answer on the thread of the window.
        if (!PostMessage(window, kWordsReady, 0, reinterpret_cast<LPARAM>(answer))) delete answer;
      }).detach();
    } else if (call.method_name() == "notify") {
      const std::wstring title = Wide(Get<std::string>(a, "title")), body = Wide(Get<std::string>(a, "body"));
      KjtNotice(title.c_str(), body.c_str());
      result->Success();
    } else if (call.method_name() == "askNotify") {
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
}

void WordsReady(LPARAM answer) {
  std::unique_ptr<Answer> a(reinterpret_cast<Answer*>(answer));
  a->to->Success(Value(a->words));
}

bool AlreadyOpen() {
  SetCurrentProcessExplicitAppUserModelID(L"today.knowingjesus.PilgrimWings");
  CreateMutexW(nullptr, FALSE, L"today.knowingjesus.PilgrimWings");
  if (GetLastError() != ERROR_ALREADY_EXISTS) return false;
  if (HWND w = FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"KJT PilgrimWings")) {
    if (IsIconic(w)) ShowWindow(w, SW_RESTORE);
    SetForegroundWindow(w);
  }
  return true;
}
