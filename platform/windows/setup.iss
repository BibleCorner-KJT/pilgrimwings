; SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
; SPDX-License-Identifier: GPL-2.0-or-later
; The installer for Windows. Only for this person: it asks for no administrator and changes nothing else.
[Setup]
AppId={{5B7E5D0E-6C8B-4F0B-9B0D-2F6B6B1D9A71}
AppName=KJT PilgrimWings
AppVersion={#V}
AppVerName=KJT PilgrimWings {#V}
AppPublisher=The KJT team, Knowing Jesus Today
AppPublisherURL=https://knowingjesus.today
AppSupportURL=https://knowingjesus.today
VersionInfoVersion={#V}
DefaultDirName={localappdata}\Programs\KJT PilgrimWings
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=..\..
OutputBaseFilename=pilgrimwings-windows-{#V}
SetupIconFile=icon.ico
UninstallDisplayIcon={app}\PilgrimWings.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "it"; MessagesFile: "compiler:Languages\Italian.isl"
Name: "de"; MessagesFile: "compiler:Languages\German.isl"

[InstallDelete]
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Excludes: "*.lib,*.exp"; Flags: ignoreversion recursesubdirs
Source: "..\..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\KJT PilgrimWings"; Filename: "{app}\PilgrimWings.exe"; AppUserModelID: "today.knowingjesus.PilgrimWings"
Name: "{autodesktop}\KJT PilgrimWings"; Filename: "{app}\PilgrimWings.exe"; AppUserModelID: "today.knowingjesus.PilgrimWings"

[Run]
Filename: "{app}\PilgrimWings.exe"; Flags: nowait postinstall skipifsilent
Filename: "{app}\PilgrimWings.exe"; Flags: nowait; Check: WizardSilent
