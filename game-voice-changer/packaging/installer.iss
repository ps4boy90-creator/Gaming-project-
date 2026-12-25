; Inno Setup recipe:  iscc packaging\installer.iss
#define Version "1.1.0"

[Setup]
AppId={{6E0F6C1B-5B0C-4B63-9C56-8C1D7C1F0A52}
AppName=Game Voice Changer
AppVersion={#Version}
AppPublisher=Game Voice Changer
DefaultDirName={localappdata}\Programs\GameVoiceChanger
DefaultGroupName=Game Voice Changer
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=..\dist
OutputBaseFilename=GameVoiceChangerSetup
SetupIconFile=..\build\app.ico
UninstallDisplayIcon={app}\GameVoiceChanger.exe
Compression=lzma2/fast
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Tasks]
Name: desktopicon; Description: "Put a shortcut on the desktop"

[InstallDelete]
Type: filesandordirs; Name: "{app}\_internal"

[Files]
Source: "..\dist\GameVoiceChanger\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\Game Voice Changer"; Filename: "{app}\GameVoiceChanger.exe"
Name: "{userdesktop}\Game Voice Changer"; Filename: "{app}\GameVoiceChanger.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\GameVoiceChanger.exe"; Description: "Open Game Voice Changer"; Flags: nowait postinstall skipifsilent
