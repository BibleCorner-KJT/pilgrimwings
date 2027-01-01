// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

#ifndef KJT_NATIVE_H_
#define KJT_NATIVE_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

// A read picture comes back to the window with this message.
constexpr UINT kWordsReady = WM_APP + 7;

void StartNative(flutter::BinaryMessenger* messenger, HWND window);
void WordsReady(LPARAM answer);

// True when the app is already open; then that window comes to the front.
bool AlreadyOpen();

#endif  // KJT_NATIVE_H_
