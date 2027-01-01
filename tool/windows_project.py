# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Tells Flutter's Windows project of our own files, the name of the app, and the size of its window."""


def change(file, *pairs):
    s = open(file, encoding='utf-8').read()
    for a, b in pairs:
        assert a in s, (file, a)
        s = s.replace(a, b)
    open(file, 'w', encoding='utf-8', newline='\n').write(s)


change('windows/CMakeLists.txt', ('set(BINARY_NAME "safe_travels")', 'set(BINARY_NAME "PilgrimWings")'))
change('windows/runner/CMakeLists.txt',
       ('  "main.cpp"\n', '  "main.cpp"\n  "native.cpp"\n'),
       ('"dwmapi.lib")\n', '''"dwmapi.lib" kjt_words)

# Windows' own reader of printed words. It needs exceptions, so it is built apart.
add_library(kjt_words STATIC "words.cpp")
target_compile_features(kjt_words PRIVATE cxx_std_17)
target_compile_options(kjt_words PRIVATE /EHsc /W3)
target_compile_definitions(kjt_words PRIVATE "NOMINMAX")
target_link_libraries(kjt_words PUBLIC "windowsapp.lib" "advapi32.lib")
'''))
change('windows/runner/flutter_window.cpp',
       ('#include "flutter/generated_plugin_registrant.h"\n', '#include "flutter/generated_plugin_registrant.h"\n#include "native.h"\n'),
       ('  RegisterPlugins(flutter_controller_->engine());\n',
        '  RegisterPlugins(flutter_controller_->engine());\n  StartNative(flutter_controller_->engine()->messenger(), GetHandle());\n'),
       ('    case WM_FONTCHANGE:\n', '    case kWordsReady:\n      if (flutter_controller_) WordsReady(lparam);\n      return 0;\n    case WM_FONTCHANGE:\n'))
change('windows/runner/main.cpp',
       ('#include "flutter_window.h"\n', '#include "flutter_window.h"\n#include "native.h"\n'),
       ('  // Initialize COM,', '  if (AlreadyOpen()) return EXIT_SUCCESS;\n\n  // Initialize COM,'),
       ('  Win32Window::Point origin(10, 10);\n  Win32Window::Size size(1280, 720);\n', '''  // In the middle, and never larger than the screen.
  RECT work{0, 0, 1280, 800};
  SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
  const int dpi = static_cast<int>(GetDpiForSystem());
  const int room_w = (work.right - work.left) * 96 / dpi, room_h = (work.bottom - work.top) * 96 / dpi;
  const int w = room_w > 1260 ? 1200 : room_w * 94 / 100, h = room_h > 860 ? 820 : room_h * 94 / 100;
  Win32Window::Point origin(work.left * 96 / dpi + (room_w - w) / 2, work.top * 96 / dpi + (room_h - h) / 2);
  Win32Window::Size size(w, h);
'''),
       ('L"safe_travels"', 'L"KJT PilgrimWings"'))
# The folder of the person's own data is made of the two names "KJT" and "PilgrimWings": they must never change.
change('windows/runner/Runner.rc',
       ('"CompanyName", "today.knowingjesus"', '"CompanyName", "KJT"'),
       ('"FileDescription", "safe_travels"', '"FileDescription", "KJT PilgrimWings"'),
       ('"InternalName", "safe_travels"', '"InternalName", "PilgrimWings"'),
       ('"safe_travels.exe"', '"PilgrimWings.exe"'),
       ('"ProductName", "safe_travels"', '"ProductName", "PilgrimWings"'),
       ('today.knowingjesus. All rights reserved.', 'The KJT team, Knowing Jesus Today. GPL-2.0-or-later.'))
