[Setup]
AppId={{9212EA63-ACEA-40AB-B434-6F86CE61D3D7}
AppName=Meguri
SetupIconFile=meguri-srs.ico
AppVersion={#Version}
DefaultDirName={localappdata}\Programs\meguri-srs
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\meguri-srs.exe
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

[InstallDelete]
Type: files; Name: "{app}\kioku.exe"; Check: UpgradingKioku
Type: files; Name: "{autoprograms}\Kioku.lnk"; Check: UpgradingKioku
Type: files; Name: "{autodesktop}\Kioku.lnk"; Check: UpgradingKioku

[Icons]
Name: "{autoprograms}\Meguri SRS"; Filename: "{app}\meguri-srs.exe"
Name: "{autodesktop}\Meguri SRS"; Filename: "{app}\meguri-srs.exe"; Tasks: desktopicon

[Code]
function UpgradingKioku: Boolean;
var
  PreviousDir: String;
begin
  Result := RegQueryStringValue(HKCU,
    'Software\Microsoft\Windows\CurrentVersion\Uninstall\{9212EA63-ACEA-40AB-B434-6F86CE61D3D7}_is1',
    'InstallLocation', PreviousDir) and
    (CompareText(AddBackslash(PreviousDir), AddBackslash(ExpandConstant('{app}'))) = 0);
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = wpSelectDir) and FileExists(ExpandConstant('{app}\portable.flag')) then
  begin
    MsgBox('Select a folder outside the portable copy of Meguri.', mbError, MB_OK);
    Result := False;
  end;
end;
