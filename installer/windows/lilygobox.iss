#ifndef AppVersion
  #error AppVersion must be supplied by the build script.
#endif
#ifndef ReleaseDir
  #define ReleaseDir "..\..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{ADCE099E-0B2F-43CE-B6DD-C2688E9C437D}
AppName=LilygoBox
AppVersion={#AppVersion}
AppPublisher=LILYGO
DefaultDirName={localappdata}\Programs\LilygoBox
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
OutputDir=..\..\build\installer
OutputBaseFilename=LilygoBox-windows-x64-setup-{#AppVersion}
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
CloseApplications=no
RestartApplications=no
UninstallDisplayName=LilygoBox
UninstallDisplayIcon={app}\lilygobox-windows-x64.exe
WizardStyle=modern
LanguageDetectionMethod=uilanguage
ShowLanguageDialog=yes
LicenseFile=..\..\build\installer\LICENSE.rtf

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[CustomMessages]
english.UninstallOptions=LilygoBox Uninstall
english.UninstallDataDescription=By default, only LilygoBox is uninstalled. Your settings, account sign-in, device pairing records and firmware cache are kept for reinstallation.
english.RemoveUserData=Also delete LilygoBox user data
english.RemoveUserDataWarning=This permanently removes settings, locally saved GitHub sign-in information, device pairing records and firmware cache. You will need to sign in and pair devices again after reinstalling. Your devices will not be reset.
english.ContinueUninstall=Uninstall
english.UninstallEntryFailed=Unable to configure the uninstall entry. Please reinstall LilygoBox before uninstalling.
english.ExitBeforeUninstall=Please fully exit LilygoBox, including its tray process, before uninstalling.
english.ExitBeforeInstall=Please fully exit LilygoBox, including its tray process, before installing. If a device firmware update is in progress, wait for it to finish first, then exit the application and retry.
english.ConfirmCloseBeforeInstall=LilygoBox is currently running. Click "OK" to close it safely and continue installing. If a device firmware update is in progress, wait for it to finish or click "Cancel".
english.ConfirmCloseBeforeUninstall=LilygoBox is currently running. Click "OK" to close it safely and continue uninstalling.
english.UserDataDeleteFailed=Some LilygoBox user data could not be deleted. Close any programs using these folders, then remove them manually:
english.UninstallSucceeded=LilygoBox has been uninstalled successfully.
english.UninstallSucceededDataKept=LilygoBox has been uninstalled successfully. Your user data was kept.
english.UninstallSucceededDataRemoved=LilygoBox and its user data have been removed successfully.
english.UninstallDataCleanupFailed=LilygoBox was uninstalled, but some user data could not be removed. You can remove the listed folders manually:
chinesesimplified.UninstallOptions=LilygoBox 卸载
chinesesimplified.UninstallDataDescription=默认仅卸载 LilygoBox，保留设置、账号登录信息、设备配对记录和固件缓存，方便重新安装。
chinesesimplified.RemoveUserData=同时删除 LilygoBox 用户数据
chinesesimplified.RemoveUserDataWarning=将永久删除设置、本机保存的 GitHub 登录信息、设备配对记录和固件缓存。重新安装后需要重新登录和配对，设备本身不会被重置。
chinesesimplified.ContinueUninstall=卸载
chinesesimplified.UninstallEntryFailed=无法配置卸载入口，请重新安装 LilygoBox 后再卸载。
chinesesimplified.ExitBeforeUninstall=请先完全退出 LilygoBox（包括托盘进程），再进行卸载。
chinesesimplified.ExitBeforeInstall=请先完全退出 LilygoBox（包括托盘进程），再进行安装。如果正在更新设备固件，请等待更新结束后再退出应用并重试。
chinesesimplified.ConfirmCloseBeforeInstall=LilygoBox 正在运行，点击“确定”安全关闭程序后继续安装。如果正在更新设备固件，请等待完成或点击“取消”。
chinesesimplified.ConfirmCloseBeforeUninstall=LilygoBox 正在运行，点击“确定”安全关闭程序后继续卸载。
chinesesimplified.UserDataDeleteFailed=部分 LilygoBox 用户数据未能删除。请关闭占用这些目录的程序后手动清理：
chinesesimplified.UninstallSucceeded=LilygoBox 已成功卸载。
chinesesimplified.UninstallSucceededDataKept=LilygoBox 已成功卸载，用户数据已保留。
chinesesimplified.UninstallSucceededDataRemoved=LilygoBox 及其用户数据已成功删除。
chinesesimplified.UninstallDataCleanupFailed=LilygoBox 已卸载，但部分用户数据未能删除。你可以手动清理以下目录：

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Excludes: "kernel_blob.bin,*.pdb,*.ilk,*.exp,*.lib"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\LilygoBox"; Filename: "{app}\lilygobox-windows-x64.exe"; WorkingDir: "{app}"; AppUserModelID: "LILYGO.LilygoBox"
Name: "{userdesktop}\LilygoBox"; Filename: "{app}\lilygobox-windows-x64.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\LILYGO.LilygoBox"; ValueType: string; ValueName: "DisplayName"; ValueData: "LilygoBox"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\LILYGO.LilygoBox"; ValueType: string; ValueName: "IconUri"; ValueData: "{app}\toast_icon.png"
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\LILYGO.LilygoBox"; ValueType: string; ValueName: "IconBackgroundColor"; ValueData: "00000000"

[Run]
Filename: "{app}\lilygobox-windows-x64.exe"; Description: "{cm:LaunchProgram,LilygoBox}"; Flags: nowait postinstall skipifsilent

[Code]
const
  AppMutexName = 'Local\LilygoBox.Main.5D67190D-7E46-4EA8-A99B-9C2E25668A0D';
  ExitMessageName = 'LilygoBox.Exit.5D67190D-7E46-4EA8-A99B-9C2E25668A0D';

function RegisterWindowMessage(lpString: String): Cardinal;
  external 'RegisterWindowMessageW@user32.dll stdcall';
function PostMessage(hWnd: HWND; Msg: Cardinal; wParam, lParam: Longint): BOOL;
  external 'PostMessageW@user32.dll stdcall';

var
  RemoveUserData: Boolean;
  ShowUninstallResult: Boolean;

function CloseRunningAppSafely(): Boolean;
var
  ExitMsg: Cardinal;
  Attempt: Integer;
begin
  Result := not CheckForMutexes(AppMutexName);
  if Result then
    Exit;
  ExitMsg := RegisterWindowMessage(ExitMessageName);
  if ExitMsg <> 0 then
    PostMessage(HWND_BROADCAST, ExitMsg, 0, 0);
  // 仅发安全退出信号并等待互斥锁释放；超时说明应用拒绝退出（如正在升级或旧版本），不强杀进程。
  for Attempt := 1 to 55 do
  begin
    Sleep(150);
    if not CheckForMutexes(AppMutexName) then
    begin
      Result := True;
      Exit;
    end;
  end;
  Result := False;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  UninstallKey: String;
begin
  if CurStep = ssDone then
  begin
    UninstallKey := 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{ADCE099E-0B2F-43CE-B6DD-C2688E9C437D}_is1';
    // 普通入口保留自定义确认和进度窗口，仅跳过 Inno Setup 的重复确认。
    if not RegWriteStringValue(HKCU, UninstallKey, 'UninstallString',
      '"' + ExpandConstant('{uninstallexe}') + '" /SILENT /LILYGOBOXINTERACTIVE') then
      MsgBox(CustomMessage('UninstallEntryFailed'), mbError, MB_OK);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if not CheckForMutexes(AppMutexName) then
    Exit;
  if not WizardSilent then
  begin
    if MsgBox(CustomMessage('ConfirmCloseBeforeInstall'), mbConfirmation, MB_OKCANCEL) <> IDOK then
    begin
      Result := CustomMessage('ExitBeforeInstall');
      Exit;
    end;
  end;
  if not CloseRunningAppSafely() then
    Result := CustomMessage('ExitBeforeInstall');
end;

function InitializeUninstall(): Boolean;
var
  OptionsForm: TSetupForm;
  DescriptionLabel, WarningLabel: TNewStaticText;
  RemoveDataCheck: TNewCheckBox;
  ContinueButton, CancelButton: TNewButton;
  ParameterIndex: Integer;
begin
  Result := False;
  RemoveUserData := False;
  ShowUninstallResult := not UninstallSilent;
  for ParameterIndex := 1 to ParamCount do
    if CompareText(ParamStr(ParameterIndex), '/LILYGOBOXINTERACTIVE') = 0 then
      ShowUninstallResult := True;
  if CheckForMutexes(AppMutexName) then
  begin
    if ShowUninstallResult then
    begin
      if (MsgBox(CustomMessage('ConfirmCloseBeforeUninstall'), mbConfirmation, MB_OKCANCEL) <> IDOK) or
         (not CloseRunningAppSafely()) then
      begin
        MsgBox(CustomMessage('ExitBeforeUninstall'), mbInformation, MB_OK);
        Exit;
      end;
    end
    else if not CloseRunningAppSafely() then
      Exit;
  end;
  if not ShowUninstallResult then
  begin
    Result := True;
    Exit;
  end;

  OptionsForm := CreateCustomForm(ScaleX(480), ScaleY(250), False, True);
  try
    OptionsForm.Caption := CustomMessage('UninstallOptions');
    OptionsForm.ClientWidth := ScaleX(480);
    OptionsForm.ClientHeight := ScaleY(250);
    DescriptionLabel := TNewStaticText.Create(OptionsForm);
    DescriptionLabel.Parent := OptionsForm;
    DescriptionLabel.SetBounds(ScaleX(20), ScaleY(20), ScaleX(440), ScaleY(64));
    DescriptionLabel.AutoSize := False;
    DescriptionLabel.WordWrap := True;
    DescriptionLabel.Caption := CustomMessage('UninstallDataDescription');
    RemoveDataCheck := TNewCheckBox.Create(OptionsForm);
    RemoveDataCheck.Parent := OptionsForm;
    RemoveDataCheck.SetBounds(ScaleX(20), ScaleY(96), ScaleX(440), ScaleY(28));
    RemoveDataCheck.Caption := CustomMessage('RemoveUserData');
    RemoveDataCheck.Checked := False;
    WarningLabel := TNewStaticText.Create(OptionsForm);
    WarningLabel.Parent := OptionsForm;
    WarningLabel.SetBounds(ScaleX(20), ScaleY(136), ScaleX(440), ScaleY(60));
    WarningLabel.AutoSize := False;
    WarningLabel.WordWrap := True;
    WarningLabel.Caption := CustomMessage('RemoveUserDataWarning');
    ContinueButton := TNewButton.Create(OptionsForm);
    ContinueButton.Parent := OptionsForm;
    ContinueButton.SetBounds(ScaleX(284), ScaleY(210), ScaleX(84), ScaleY(26));
    ContinueButton.Caption := CustomMessage('ContinueUninstall');
    ContinueButton.ModalResult := mrOk;
    ContinueButton.Default := True;
    CancelButton := TNewButton.Create(OptionsForm);
    CancelButton.Parent := OptionsForm;
    CancelButton.SetBounds(ScaleX(376), ScaleY(210), ScaleX(84), ScaleY(26));
    CancelButton.Caption := SetupMessage(msgButtonCancel);
    CancelButton.ModalResult := mrCancel;
    CancelButton.Cancel := True;
    OptionsForm.ActiveControl := ContinueButton;
    Result := OptionsForm.ShowModal = mrOk;
    if Result then
      RemoveUserData := RemoveDataCheck.Checked;
  finally
    OptionsForm.Free;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  RoamingData, LocalData, FailedPaths: String;
begin
  if (CurUninstallStep = usPostUninstall) and ShowUninstallResult then
  begin
    FailedPaths := '';
    if RemoveUserData then
    begin
      RoamingData := ExpandConstant('{userappdata}\LILYGO\LilygoBox');
      LocalData := ExpandConstant('{localappdata}\LILYGO\lilygobox');
      if DirExists(RoamingData) then
        if not DelTree(RoamingData, True, True, True) then
          FailedPaths := RoamingData;
      if DirExists(LocalData) then
        if not DelTree(LocalData, True, True, True) then
          FailedPaths := FailedPaths + #13#10 + LocalData;
    end;
    if FailedPaths <> '' then
      MsgBox(CustomMessage('UninstallDataCleanupFailed') + #13#10 + FailedPaths, mbError, MB_OK)
    else if RemoveUserData then
      MsgBox(CustomMessage('UninstallSucceededDataRemoved'), mbInformation, MB_OK)
    else
      MsgBox(CustomMessage('UninstallSucceededDataKept'), mbInformation, MB_OK);
  end;
end;
