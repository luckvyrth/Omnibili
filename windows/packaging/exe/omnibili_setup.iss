; Omnibili Windows x64 Inno Setup Installer Script
; Build output from: build\windows\x64\runner\Release

[Setup]
AppId={{8D6E4A21-3C1F-4B9E-A5D2-7E9B12340001}
AppName=Omnibili
AppVersion=1.0.0
AppPublisher=Omnibili
DefaultDirName={autopf}\Omnibili
DisableProgramGroupPage=yes
OutputDir=.
OutputBaseFilename=Omnibili-Setup-x64
Compression=lzma
SolidCompression=yes
SetupIconFile=..\..\..\assets\icons\app_icon.ico
WizardStyle=modern
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Code]
procedure KillOldProcess;
var ResultCode: Integer;
begin
  Exec('taskkill', '/F /IM omnibili.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

function InitializeSetup(): Boolean;
begin
  KillOldProcess;
  Result := True;
end;

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce
Name: "launchAtStartup"; Description: "{cm:AutoStartProgram,Omnibili}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Omnibili"; Filename: "{app}\omnibili.exe"
Name: "{autodesktop}\Omnibili"; Filename: "{app}\omnibili.exe"; Tasks: desktopicon
Name: "{userstartup}\Omnibili"; Filename: "{app}\omnibili.exe"; WorkingDir: "{app}"; Tasks: launchAtStartup

[Registry]
Root: HKCU; Subkey: "Software\Classes\bilibili"; ValueType: string; ValueData: "URL:Bilibili Protocol"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\bilibili"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\bilibili\DefaultIcon"; ValueType: string; ValueData: "{app}\omnibili.exe,0"
Root: HKCU; Subkey: "Software\Classes\bilibili\shell\open\command"; ValueType: string; ValueData: """{app}\omnibili.exe"" ""%1"""

[Run]
Filename: "{app}\omnibili.exe"; Description: "{cm:LaunchProgram,Omnibili}"; Flags: runascurrentuser nowait postinstall skipifsilent
