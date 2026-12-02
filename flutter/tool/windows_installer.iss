; 云林有风 Windows 安装包（Inno Setup 6）
;
; 由 CI 调用：
;   ISCC.exe /DAppVersion=1.1.2 tool\windows_installer.iss
; 产物：build\package\hanphone-blog_<版本>_windows-amd64-setup.exe

#ifndef AppVersion
  #define AppVersion "1.1.2"
#endif

#define AppName "云林有风"
#define AppPublisher "Hanphone"
#define AppExeName "hanphone_blog.exe"

[Setup]
AppId={{7F3D8C1E-2C9A-4A92-8F4D-6B6F3E2A9C11}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL=https://hanphone.cn
AppSupportURL=https://hanphone.cn
; 安装目录用 ASCII，避免脚本/备份工具在中文路径下出问题；显示名仍用中文。
DefaultDirName={localappdata}\Programs\HanphoneBlog
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\build\package
OutputBaseFilename=hanphone-blog_{#AppVersion}_windows-amd64-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExeName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
; 安装包本身就是 Flutter 构建产物，不需要额外的 redist 检查。

[Languages]
Name: "chinesesimp"; MessagesFile: "ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加快捷方式："; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExeName}"; WorkingDir: "{app}"
Name: "{group}\卸载 {#AppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "启动 {#AppName}"; Flags: nowait postinstall skipifsilent
