#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif

[Setup]
AppName=轻剪
AppVersion={#AppVersion}
AppPublisher=轻剪
DefaultDirName={autopf}\QingJian
DefaultGroupName=轻剪
OutputDir=dist
OutputBaseFilename=QingJian-Setup-{#AppVersion}
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Files]
Source: "payload\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\轻剪"; Filename: "{app}\ql_editor.exe"
Name: "{autodesktop}\轻剪"; Filename: "{app}\ql_editor.exe"

[Run]
Filename: "{app}\ql_editor.exe"; Description: "打开轻剪"; Flags: nowait postinstall skipifsilent
