// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

#ifndef KJT_WORDS_H_
#define KJT_WORDS_H_

#include <cstddef>
#include <cstdint>

// The printed words of a picture file, in UTF-8. Takes its time: never on the thread of the window. Give it back to free().
char* KjtWords(const uint8_t* data, size_t size);
void KjtNotice(const wchar_t* title, const wchar_t* body);

#endif  // KJT_WORDS_H_
