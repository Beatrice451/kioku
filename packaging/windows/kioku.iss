[Setup]
AppId={{9212EA63-ACEA-40AB-B434-6F86CE61D3D7}
AppName=Kioku
SetupIconFile=kioku.ico
AppVersion={#Version}
DefaultDirName={localappdata}\Programs\Kioku
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\kioku.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\Kioku"; Filename: "{app}\kioku.exe"
Name: "{autodesktop}\Kioku"; Filename: "{app}\kioku.exe"; Tasks: desktopicon

[Code]
function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = wpSelectDir) and FileExists(ExpandConstant('{app}\portable.flag')) then
  begin
    MsgBox('Select a folder outside the portable copy of Kioku.', mbError, MB_OK);
    Result := False;
  end;
end;
