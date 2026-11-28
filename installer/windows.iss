#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif

[Setup]
AppName=q剪
AppVersion={#AppVersion}
AppPublisher=q剪
DefaultDirName={autopf}\q剪
DefaultGroupName=q剪
OutputDir=dist
OutputBaseFilename=qjian-Setup-{#AppVersion}
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Files]
Source: "payload\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\q剪"; Filename: "{app}\ql_editor.exe"
Name: "{autodesktop}\q剪"; Filename: "{app}\ql_editor.exe"

[Run]
Filename: "{app}\ql_editor.exe"; Description: "打开q剪"; Flags: nowait postinstall skipifsilent
