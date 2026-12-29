@echo off
setlocal
title Installing Pu.Ti Lyric Studio Desktop App
echo ==============================================================
echo   Pu.Ti Lyric Studio - Windows Desktop App Installer (.EXE)
echo ==============================================================
echo.
set "SELF=%~f0"
set "PKG_DIR=%~dp0"
set "APP_URL=https://ais-dev-3tfjx42eh7wdasnvw6m2yr-974315282658.asia-southeast1.run.app"
set "TMP_PS=%TEMP%\puti-install-app.ps1"
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS_EXE%" set "PS_EXE=powershell.exe"
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "$c=[IO.File]::ReadAllText($env:SELF,[Text.Encoding]::UTF8);$s=$c.LastIndexOf('#PS_'+'BEGIN');$e=$c.LastIndexOf('#PS_'+'END');if($s -lt 0 -or $e -le $s){exit 2};[IO.File]::WriteAllText($env:TMP_PS,$c.Substring($s,$e-$s),[Text.Encoding]::UTF8)"
if errorlevel 1 (
  echo Failed to prepare installer script.
  pause
  exit /b 1
)
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%TMP_PS%"
set "ERR=%ERRORLEVEL%"
del /f /q "%TMP_PS%" >nul 2>&1
if not "%ERR%"=="0" (
  echo.
  echo Installation encountered an error. Please review the message above.
  pause
  exit /b %ERR%
)
echo.
echo Done! Look for the blue "B" App icon on your Desktop.
timeout /t 3 >nul
exit /b 0
#PS_BEGIN
$ErrorActionPreference = "Stop"
$AppUrl = $env:APP_URL
$InstallerSelf = $env:SELF
$PkgDir = $env:PKG_DIR

try {
  if (-not $AppUrl) { throw "Missing App URL." }
  $AppName = "ពូ.ទិ និពន្ធទំនុក"
  $AppDesc = "ពូ.ទិ និពន្ធទំនុក - កម្មវិធីនិពន្ធទំនុកចម្រៀងខ្មែរ"
  $AppDir = Join-Path $env:LOCALAPPDATA "PuTiLyricStudio"
  New-Item -ItemType Directory -Path $AppDir -Force | Out-Null

  Write-Host "[1/4] Preparing Pu.Ti Lyric Studio Logo icon..." -ForegroundColor Cyan
  $IconPath = Join-Path $AppDir "puti-logo.ico"
  $SiblingIco = if ($PkgDir) { Join-Path $PkgDir "puti-logo.ico" } else { "" }
  if ($SiblingIco -and (Test-Path -LiteralPath $SiblingIco)) {
    Copy-Item -LiteralPath $SiblingIco -Destination $IconPath -Force
  } elseif ($InstallerSelf -and (Test-Path -LiteralPath $InstallerSelf)) {
    $Lines = Get-Content -LiteralPath $InstallerSelf
    $StartIdx = [Array]::IndexOf($Lines, "#BEGIN_ICON_B64")
    $EndIdx = [Array]::IndexOf($Lines, "#END_ICON_B64")
    if ($StartIdx -ge 0 -and $EndIdx -gt ($StartIdx + 1)) {
      $B64 = ($Lines[($StartIdx + 1)..($EndIdx - 1)] -join "").Trim()
      if ($B64.Length -gt 0) {
        [System.IO.File]::WriteAllBytes($IconPath, [Convert]::FromBase64String($B64))
      }
    }
  }

  Write-Host "[2/4] Building native Windows Desktop App (.exe) with your Logo..." -ForegroundColor Cyan
  $ExePath = Join-Path $AppDir "PuTi-Lyric-Studio.exe"
  $CsPath = Join-Path $AppDir "PuTiLauncher.cs"
  $EscapedUrl = $AppUrl.Replace('\', '\\').Replace('"', '\"')

  $CsSource = @"
using System;
using System.Diagnostics;
using System.IO;
using Microsoft.Win32;

class PuTiLyricStudioApp {
  [STAThread]
  static void Main() {
    string url = "$EscapedUrl";
    string browser = FindBrowser();
    try {
      if (!string.IsNullOrEmpty(browser)) {
        ProcessStartInfo psi = new ProcessStartInfo();
        psi.FileName = browser;
        psi.Arguments = "--app=" + url + " --window-size=1360,860";
        psi.WorkingDirectory = Path.GetDirectoryName(browser);
        psi.UseShellExecute = false;
        Process.Start(psi);
      } else {
        Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
      }
    } catch {
      try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); } catch { }
    }
  }
  static string FindBrowser() {
    string[] regApps = { "chrome.exe", "msedge.exe", "brave.exe" };
    foreach (string app in regApps) {
      string p = ReadAppPath(Registry.LocalMachine, app) ?? ReadAppPath(Registry.CurrentUser, app);
      if (!string.IsNullOrEmpty(p) && File.Exists(p)) return p;
    }
    string[] bases = {
      Environment.GetEnvironmentVariable("ProgramFiles"),
      Environment.GetEnvironmentVariable("ProgramFiles(x86)"),
      Environment.GetEnvironmentVariable("LOCALAPPDATA")
    };
    string[] rels = {
      @"Google\Chrome\Application\chrome.exe",
      @"Microsoft\Edge\Application\msedge.exe",
      @"BraveSoftware\Brave-Browser\Application\brave.exe"
    };
    foreach (string r in rels) {
      foreach (string b in bases) {
        if (string.IsNullOrEmpty(b)) continue;
        string p = Path.Combine(b, r);
        if (File.Exists(p)) return p;
      }
    }
    return null;
  }
  static string ReadAppPath(RegistryKey root, string exeName) {
    try {
      using (RegistryKey k = root.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\" + exeName)) {
        if (k != null) {
          object v = k.GetValue("");
          if (v != null) return v.ToString().Trim('"');
        }
      }
    } catch { }
    return null;
  }
}
"@
  [System.IO.File]::WriteAllText($CsPath, $CsSource, [System.Text.Encoding]::UTF8)

  $CscCandidates = @(
    (Join-Path $env:SystemRoot "Microsoft.NET\Framework64\v4.0.30319\csc.exe"),
    (Join-Path $env:SystemRoot "Microsoft.NET\Framework\v4.0.30319\csc.exe")
  )
  $CscExe = ""
  foreach ($c in $CscCandidates) {
    if (Test-Path -LiteralPath $c) { $CscExe = $c; break }
  }

  $BuiltExe = $false
  if ($CscExe) {
    $CscArgs = @("/nologo", "/target:winexe", "/optimize+", "/out:$ExePath")
    if (Test-Path -LiteralPath $IconPath) { $CscArgs += "/win32icon:$IconPath" }
    $CscArgs += $CsPath
    & $CscExe @CscArgs | Out-Null
    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $ExePath)) {
      $BuiltExe = $true
    }
  }
  Remove-Item -LiteralPath $CsPath -Force -ErrorAction SilentlyContinue

  function New-KhmerShortcut([string]$Dir, [string]$Target, [string]$ArgsText, [string]$IconLoc) {
    if (-not $Dir -or -not (Test-Path -LiteralPath $Dir)) { return }
    $TmpLnk = Join-Path $Dir "PuTi-Lyric-Studio-Temp.lnk"
    $FinalLnk = Join-Path $Dir ($AppName + ".lnk")
    $Wsh = New-Object -ComObject WScript.Shell
    $Lnk = $Wsh.CreateShortcut($TmpLnk)
    $Lnk.TargetPath = $Target
    if ($ArgsText) { $Lnk.Arguments = $ArgsText }
    if ($Target -and (Test-Path -LiteralPath $Target)) { $Lnk.WorkingDirectory = Split-Path -Parent $Target }
    if ($IconLoc) { $Lnk.IconLocation = $IconLoc }
    $Lnk.Description = $AppDesc
    $Lnk.Save()
    if (Test-Path -LiteralPath $FinalLnk) { Remove-Item -LiteralPath $FinalLnk -Force -ErrorAction SilentlyContinue }
    try {
      [System.IO.File]::Move($TmpLnk, $FinalLnk)
    } catch {
      $FallbackLnk = Join-Path $Dir "PuTi-Lyric-Studio.lnk"
      if (Test-Path -LiteralPath $FallbackLnk) { Remove-Item -LiteralPath $FallbackLnk -Force -ErrorAction SilentlyContinue }
      [System.IO.File]::Move($TmpLnk, $FallbackLnk)
    }
  }

  Write-Host "[3/4] Placing App on Desktop and Start Menu..." -ForegroundColor Cyan
  $DesktopDir = [Environment]::GetFolderPath("Desktop")
  $StartMenuDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"

  if ($BuiltExe) {
    # Place the REAL native Windows .exe directly on Desktop with embedded blue B Logo
    $DesktopExe = Join-Path $DesktopDir ($AppName + ".exe")
    try {
      [System.IO.File]::Copy($ExePath, $DesktopExe, $true)
    } catch {
      New-KhmerShortcut $DesktopDir $ExePath "" ($ExePath + ",0")
    }
    New-KhmerShortcut $StartMenuDir $ExePath "" ($ExePath + ",0")
  } else {
    # Fallback if .NET csc.exe is unavailable
    $RelBrowsers = @(
      "Google\Chrome\Application\chrome.exe",
      "Microsoft\Edge\Application\msedge.exe",
      "BraveSoftware\Brave-Browser\Application\brave.exe"
    )
    $Bases = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:LOCALAPPDATA) | Where-Object { $_ }
    $Browser = ""
    foreach ($rel in $RelBrowsers) {
      foreach ($base in $Bases) {
        $p = Join-Path $base $rel
        if (Test-Path -LiteralPath $p) { $Browser = $p; break }
      }
      if ($Browser) { break }
    }
    $IconLoc = if (Test-Path -LiteralPath $IconPath) { $IconPath + ",0" } else { "" }
    $Target = if ($Browser) { $Browser } else { $AppUrl }
    $ArgsText = if ($Browser) { "--app=" + $AppUrl } else { "" }
    New-KhmerShortcut $DesktopDir $Target $ArgsText $IconLoc
    New-KhmerShortcut $StartMenuDir $Target $ArgsText $IconLoc
  }

  $Ie4 = Join-Path $env:SystemRoot "System32\ie4uinit.exe"
  if (Test-Path -LiteralPath $Ie4) {
    Start-Process -FilePath $Ie4 -ArgumentList "-show" -WindowStyle Hidden -ErrorAction SilentlyContinue
  }

  Write-Host "[4/4] Success! Launching Pu.Ti Lyric Studio App..." -ForegroundColor Green
  if ($BuiltExe) {
    Start-Process -FilePath $ExePath
  } else {
    Start-Process $AppUrl
  }
} catch {
  Write-Host ("[ERROR] " + $_.Exception.Message) -ForegroundColor Red
  exit 1
}
#PS_END
#BEGIN_ICON_B64
AAABAAQAQEAAAAEAIAAoQgAARgAAADAwAAABACAAqCUAAG5CAAAgIAAAAQAgAKgQAAAWaAAAEBAA
AAEAIABoBAAAvngAACgAAABAAAAAgAAAAAEAIAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAP9SAAD/UgAA/1IAA/9SAAb/UgAK/1IADf9SAA//UgAP/1IADf9SAAr/UgAH/1IA
BP9SAAD/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAP9SAAD/UgAA/1IAA/9SABT/UgAu/1IATP9SAGr/UgCF/1IAm/9SAKz/UgC4/1IA
v/9SAMf/UgDM/1IAzP9SAMj/UgDA/1IAuf9SAK7/UgCd/1IAiP9SAG7/UgBQ/1IAMf9SABf/UgAF
/1IAAP9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9SAA3/UgA2/1IAcP9SAKf/UgDR/1IA
6/9SAPr/UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA+/9SAO7/UgDV/1IArf9SAHf/UgA9/1IAEP9SAAD/UgAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP9SAAD/UgAC/1IA
Jv9SAHT/UgDA/1IA7/9SAP7/UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA8v9SAMj/UgB+/1IALv9SAAT/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAA/1IAAP9SAAH/UgAo/1IAi/9SAOD/UgD+/1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAOf/UgCY/1IAMv9S
AAL/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9SAA7/UgBv/1IA3f9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAOb/UgB//1IAFf9SAAD/UgAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA
/1IAAP9SACb/UgCs/1IA+v9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
/f9SALz/UgAz/1IAAP9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9SADf/UgDL/1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA2f9SAEj/UgAA/1IAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9SADb/
UgDV/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgDi/1IASP9SAAD/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAD/UgAA/1IAAP9SACP/UgDJ/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9RAP//UAD//1AA//9QAP//TwD//08A//9PAP//TwD//08A//9PAP//TwD//08A
//9PAP//TwD//08A//9PAP//TwD//08A//9PAP//TwD//08A//9PAP//TwD//08A//9PAP//UQD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SANn/UgAz/1IAAP9SAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/1IAAP9SAAz/UgCl/1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9QAP//Yhb//4NC//+HR///h0b//5BY
//+WZP//lWP//5Vj//+VY///lWP//5Vj//+VY///lWP//5Vj//+VY///lWP//5Vj//+VY///lWP/
/5Vj//+VY///lWP//5Zk//+QXP//fkD//2IY//9RAf//UQD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IAu/9SABb/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAA/1IAAP9SAAD/UgBn/1IA+f9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1EA
//9cEP//nG3//9nF///cu///2bX//9m1///w4v//////////////////////////////////////
/////////////////////////////////////////////////////////////v7///j1///h0///
pXv//2EX//9QAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP7/UgB//1IAAf9S
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP9SAAD/UgAh/1IA1f9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1EA//9lHP//xqv///38///79v//3r7//9m0///Ztf//8OL/
////////////////////////////////////////////////////////////////////////////
//////////////////////////////////////7+///RvP//bSn//1AA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA5f9SADP/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AP9SAAD/UgAA/1IAfv9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9aDf//w6b/
////////////+vb//96+///ZtP//2bX///Di////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////
/////////9G7//9hF///UQD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgCY/1IA
A/9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAHv9SANb/UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9QAP//lGH///v6//////////////r2///evv//2bT//9m1///w4v//
////////////////////////////////////////////////////////////////////////////
/////////////////////////////////////////////////v//pXv//1EA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA5v9SAC//UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA
/1IAAP9SAGP/UgD9/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9RAP//Wgz//9K9////////
///////////69v//3r7//9m0///Ztf//8OL/////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////
/////////////+DS//9iGP//UQD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgB+
/1IAAP9SAAAAAAAAAAAAAAAAAAAAAAAA/1IAAP9SAAf/UgCw/1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UAD//28r///w6P//////////////////+vb//96+///ZtP//2bX///Di////
////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////49f//fUD//1AA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IAyP9SABH/UgAAAAAAAAAAAAAAAAAAAAAAAP9SAAD/
UgAo/1IA5f9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//08A//9/Qv//+fb/////////
//////////r2///evv//2bT//9m1///w4v//////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////
/////////////v7//5Bc//9PAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAPL/
UgA9/1IAAAAAAAAAAAAAAAAAAP9SAAD/UgAA/1IAXP9SAP3/UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9PAP//hEn///v5///////////////////69v//3r7//9m0///Ztf//8OL/////
//////////////Xx///ezv//3c3//93N///dzf//3c3//93N///dzf//3c3//97O///j1v//7uf/
//v5//////////////////////////////////////////////////+VY///TwD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IAd/9SAAD/UgAAAAAAAAAAAAD/UgAA/1IAAP9S
AJP/UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//TwD//4RJ///7+f//////////
////////+vb//96+///ZtP//2bX///Di///////////////////Quv//YBX//10P//9dEP//XRD/
/10Q//9dEP//XRD//10Q//9dEP//YRf//2wn//+HTv//uZj//+/n////////////////////////
////////////////lWP//08A//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AK3/UgAE/1IAAAAAAAAAAAAA/1IAAP9SAAv/UgC//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//08A//+ESf//+/n///////////////////r2///evv//2bT//9m1///w4v//////
////////////zbb//1UG//9RAP//UQD//1EA//9RAP//UQD//1EA//9RAP//UQD//1EA//9QAP//
TwD//1MD//93N///0r3//////////////////////////////////5Vj//9PAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgDV/1IAF/9SAAAAAAAAAAAAAP9SAAD/UgAf/1IA
3v9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9PAP//hEn///v5////////////
///////69v//3r7//9m0///Ztf//8OL//////////////////822//9WBv//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//TwD//2cg///XxP//////////////
//////////////+VY///TwD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
7v9SADL/UgAAAAAAAAAAAAD/UgAA/1IAOP9SAPH/UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//TwD//4RJ///7+f//////////////////+vb//96+///ZtP//2bX///Di////////
///////////Ntv//Vgb//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9RAP//UAD//1AA//9S
AP//UgD//1IA//9PAP//hEr///fz////////////////////////lWP//08A//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAPv/UgBQ/1IAAAAAAAAAAAAA/1IAAP9SAFP/UgD8
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//08A//+ESf//+/n/////////////
//////r2///evv//2bT//9m1///w4v//////////////////zbb//1YG//9SAP//UgD//1EA//9f
E///r4n//7yd//+8nP//upr//6Z8//9wLP//UQD//1IA//9SAP//UQD//1sO///Ww///////////
/////////////5Vj//9PAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IAbv9SAAAAAAAAAAAAAP9SAAD/UgBs/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9PAP//hEn///v5///////////////////69v//3r7//9m0///Ztf//8OL/////////
/////////822//9WBv//UgD//1IA//9RAP//Zx///+rg////////////////////////4dL//2wn
//9QAP//UgD//1IA//9RAP//uJf///////////////////////+VY///TwD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAIj/UgAA/1IAAP9SAAD/UgAA/1IAgf9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//TwD//4RJ///7+f//////////////
////+vb//96+///ZtP//2bX///Di///////////////////Ntv//Vgb//1IA//9SAP//UQD//2cf
///q4P////////////////////////////+Zaf//TwD//1IA//9SAP//UAD//6uE////////////
////////////lWP//08A//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgCd/1IAAP9SAAD/UgAA/1IAAP9SAJP/UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//08A//+ESf//+/n///////////////////r2///evv//2bT//9m1///w4v//////////
////////zbb//1YG//9SAP//UgD//1EA//9nH///6uD/////////////////////////////onb/
/08A//9SAP//UgD//1EA//+1k////////////////////////5Vj//9PAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IArv9SAAT/UgAA/1IAAP9SAAD/UgCf/1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9PAP//hEn///v5////////////////
///69v//3r7//9m0///Ztf//8OL//////////////////822//9WBv//UgD//1IA//9RAP//Zx//
/+rg////////////////////////+PX//4NJ//9QAP//UgD//1IA//9YCv//0bz/////////////
//////////+VY///TwD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
ALn/UgAH/1IAAP9SAAD/UgAC/1IAp/9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//TwD//4RJ///7+f//////////////////+vb//96+///ZtP//2bX///Di////////////
///////Ntv//Vgb//1IA//9SAP//UQD//2Ud///h0///9vH///Tv///07v//6N3//6iA//9YCf//
UgD//1IA//9PAP//fD7///Tu////////////////////////lWP//08A//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgDA/1IACv9SAAD/UgAA/1IABP9SALD/UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//08A//+ESf//+/n/////////////////
//r2///evv//2bT//9m1///w4v//////////////////zbb//1YG//9SAP//UgD//1IA//9WBv//
cCz//3Qy//90Mv//czD//2Ye//9TBP//UQD//1IA//9QAP//YRj//863////////////////////
/////////5Vj//9PAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
yP9SAA3/UgAA/1IAAP9SAAX/UgC1/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9PAP//hEn///v5///////////////////69v//3r7//9m0///Ztf//8OL/////////////
/////822//9WBv//UgD//1IA//9SAP//UgD//1AA//9QAP//UAD//1AA//9RAP//UgD//1IA//9U
BP//cjD//8qx///+/v////////////////////////////+VY///TwD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAMz/UgAP/1IAAP9SAAD/UgAF/1IAtf9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//TwD//4RJ///7+f//////////////////
+vb//96+///ZtP//2bX///Di///////////////////Ntv//Vgb//1IA//9SAP//UgD//1IA//9R
AP//UQD//1EA//9SAP//UgD//1IA//9UBP//kl7//+rg////////////////////////////////
////////lWP//08A//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgDM
/1IAD/9SAAD/UgAA/1IABP9SAK//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//08A//+ESf//+/n///////////////////r2///evv//2bT//9m1///w4v//////////////
////zbb//1YG//9SAP//UgD//1IA//9TAv//Ww7//10Q//9dEP//Wgv//1EB//9RAP//UgD//2AV
//+lev//9fH//////////////////////////////////5Vj//9PAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IAx/9SAA3/UgAA/1IAAP9SAAL/UgCm/1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9PAP//hEn///v5///////////////////6
9v//3r7//9m0///Ztf//8OL//////////////////822//9WBv//UgD//1IA//9RAP//Yxn//821
///ez///3c3//9bD//+nff//XA///1EA//9RAP//UgP//6N3///8+///////////////////////
//////+VY///TwD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAL//
UgAK/1IAAP9SAAD/UgAA/1IAnv9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//TwD//4RJ///7+f//////////////////+vb//96+///ZtP//2bX///Di////////////////
///Ntv//Vgb//1IA//9SAP//UQD//2cf///q4P///////////////////fz//5dm//9QAP//UgD/
/1EA//9eE///2cb/////////////////////////////lWP//08A//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgC4/1IABv9SAAD/UgAA/1IAAP9SAJH/UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//08A//+ESf//+/n///////////////////r2
///evv//2bT//9m1///w4v//////////////////zbb//1YG//9SAP//UgD//1EA//9nH///6uD/
//////////////////////+2k///UQD//1IA//9SAP//UAD//62H////////////////////////
/////5Vj//9PAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IArP9S
AAP/UgAA/1IAAP9SAAD/UgB//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9PAP//hEn///v5///////////////////69v//3r7//9m0///Ztf//8OL/////////////////
/822//9WBv//UgD//1IA//9RAP//Zx///+rg////////////////////////nnD//1AA//9SAP//
UgD//08A//+Zaf////////////////////////////+VY///TwD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAJv/UgAA/1IAAAAAAAD/UgAA/1IAaf9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//TwD//4RJ///7+f//////////////////+vb/
/96+///ZtP//2bX///Di///////////////////Ntv//Vgb//1IA//9SAP//UQD//2Qb///Yxv//
6+L//+rh///l2P//uJb//2EX//9RAP//UgD//1IA//9PAP//oXb/////////////////////////
////lWP//08A//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgCF/1IA
AP9SAAAAAAAA/1IAAP9SAE//UgD7/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/08A//+ESf//+/n///////////////////r2///evv//2bT//9m1///w4v//////////////////
zbb//1YG//9SAP//UgD//1IA//9UBP//ZBv//2cf//9nH///Yhj//1QF//9RAP//UgD//1IA//9S
AP//VAP//8Kl/////////////////////////////5Vj//9PAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IAav9SAAAAAAAAAAAAAP9SAAD/UgA1/1IA7/9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9PAP//hEn///v5///////////////////69v//
3r7//9m0///Ztf//8OL//////////////////822//9WBv//UgD//1IA//9SAP//UgD//1EA//9R
AP//UQD//1EA//9SAP//UgD//1IA//9SAP//TwD//3U1///u5v//////////////////////////
//+VY///TwD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA+f9SAEz/UgAA
AAAAAAAAAAD/UgAA/1IAHP9SANv/UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
TwD//4RJ///7+f//////////////////+vb//96+///ZtP//2bX///Di///////////////////N
tv//Vgb//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9RAP//TwD//2cf
///Puf//////////////////////////////////lWP//08A//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAOv/UgAu/1IAAAAAAAAAAAAA/1IAAP9SAAn/UgC6/1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//08A//+ESf//+/n///////////////////r2///e
vv//2bT//9m1///w4v//////////////////zbb//1MG//9PAP//UAD//1AA//9QAP//UAD//1AA
//9QAP//UAD//1AA//9TAv//YBT//4tV///ayP//////////////////////////////////////
/5Vj//9PAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgDR/1IAFP9SAAAA
AAAAAAAAAP9SAAD/UgAA/1IAjP9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9P
AP//hEn///v5///////////////////69v//3r7//9m0///Ztf//8OL//////////////////+ba
//+qgv//qH///6h///+of///qH///6h///+of///qH///6mA//+vif//waT//9/Q///69///////
9/z0/9jvyP/V7sT/9Pvw//////////////////+VY///TwD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IAp/9SAAP/UgAAAAAAAAAAAAAAAAAA/1IAAP9SAFX/UgD7/1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//TwD//4RJ///7+f//////////////////+vb//96+
///ZtP//2bX///Di////////////////////////////////////////////////////////////
////////////////////////////////8fnr/43RX/9Tug7/UbkL/4DMTv/p9uD/////////////
lWP//08A//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAHD/UgAA/1IAAAAA
AAAAAAAAAAAAAP9SAAD/UgAj/1IA4P9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//08A
//9+QP//+fb///////////////////r2///evv//2bT//9m1///w4v//////////////////////
/////////////////////////////////////////////////////////////////////7Phlf9I
tgL/SLYA/0i2AP9GtQD/oNl6/////////v3//49Z//9PAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAO7/UgA3/1IAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IABP9SAKj/UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9QAP//bCf//+7l///////////////////69v//3r7/
/9m0///Ztf//8OL/////////////////////////////////////////////////////////////
//////////////////////////////+W1W3/RrUA/0m2AP9JtgD/RrUA/4LNUv/9//z///bz//96
O///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgDA/1IADf9SAAAAAAAAAAAA
AAAAAAAAAAAA/1IAAP9SAAD/UgBa/1IA+v9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1gJ///MtP//////////////////+vb//96+///ZtP//2bX///Di////////////////////////
////////////////////////////////////////////////////////////////////u+Sf/0u3
Bf9HtQD/SLUA/0e1AP+o3IX////////byv//XxP//1EA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IAdP9SAAD/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAF/9SAM7/UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9QAP//i1T///j1//////////////r2///evv//
2bT//9m1///w4v//////////////////////////////////////////////////////////////
//////////////////////////////b78v+d2Hb/Xb4c/1q9GP+R02X/7/nq///9/f//nG3//1AA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA3/9SACf/UgAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAA/1IAAP9SAAD/UgBx/1IA/v9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1cI//+2lP///v7////////69v//3r7//9m0///Ztf//8OL/////////////////////////
////////////////////////////////////////////////////////////////////////+/76
/+b13P/k9Nn/+v34////////xqr//1wQ//9RAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAIv/UgAB/1IAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAGf9SAMv/
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9RAP//XhP//7aU///59v//+/f//96+///Z
tf//2bX///Di////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////7+v//w6b//2Uc//9RAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SANz/UgAp/1IAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAA/1IAAP9SAAD/UgBX/1IA9P9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1EA//9XCf//i1T//8qv///Ytf//1rH//9ax///t3f///Pv///v5///7+f//+/n///v5
///7+f//+/n///v5///7+f//+/n///v5///7+f//+/n///v5///7+f//+/n///v5///7+v//+ff/
//Dp///Tvf//lGH//1oN//9RAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAPv/
UgBv/1IAAP9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAB/9S
AJT/UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1AA//9aDP//djD//3k0
//95NP//f0H//4RJ//+ESf//hEn//4RJ//+ESf//hEn//4RJ//+ESf//hEn//4RJ//+ESf//hEn/
/4RJ//+ESf//hEn//4RJ//+ESf//hEn//39D//9vK///Wgz//1AA//9RAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgCr/1IADv9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAP9SAAD/UgAZ/1IAuP9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UQD//1AA//9QAP//UAD//08A//9PAP//TwD//08A//9PAP//TwD/
/08A//9PAP//TwD//08A//9PAP//TwD//08A//9PAP//TwD//08A//9PAP//TwD//08A//9PAP//
UAD//1EA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgDL/1IAJv9S
AAD/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IA
AP9SACf/UgDF/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgDV/1IAN/9SAAD/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP9SAAD/UgAA/1IAJ/9SALn/UgD+/1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgDJ/1IANf9SAAD/UgAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
/1IAAP9SAAD/UgAZ/1IAlf9SAPT/UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAPn/UgCm/1IAI/9SAAD/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/1IAAP9SAAf/UgBX/1IAzP9SAP3/
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA/v9SANb/UgBm/1IADP9SAAD/UgAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAD/UgAA/1IAAP9SABn/UgBx/1IAz/9SAPr/UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD8/1IA1/9SAH7/UgAh
/1IAAP9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9S
ABf/UgBZ/1IAqP9SAOH/UgD7/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA/P9SAOb/UgCx/1IAY/9SAB3/UgAB/1IAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9SAAX/UgAj/1IAVf9SAIz/UgC7/1IA
3P9SAPD/UgD7/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD8/1IA8f9SAN//UgDA/1IAk/9SAFz/UgAo/1IAB/9SAAD/UgAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAP9SAAD/UgAA/1IACP9SABz/UgA0/1IAT/9SAGn/UgB//1IAkf9SAJ7/UgCm
/1IAr/9SALX/UgC1/1IAsP9SAKf/UgCf/1IAk/9SAIH/UgBs/1IAU/9SADj/UgAe/1IACv9SAAH/
UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAP9SAAD/UgAA/1IAAv9SAAT/UgAF/1IABf9SAAT/UgAC/1IAAP9SAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAA///////////////AA///////8AAAD/////+AAAAA/////AAA
AAA////wAAAAAA///+AAAAAAB///wAAAAAAD//+AAAAAAAH//wAAAAAAAP/+AAAAAAAAf/wAAAAA
AAA//AAAAAAAAB/4AAAAAAAAH/gAAAAAAAAP8AAAAAAAAA/wAAAAAAAAD+AAAAAAAAAH4AAAAAAA
AAfgAAAAAAAAB+AAAAAAAAADwAAAAAAAAAPAAAAAAAAAA8AAAAAAAAADwAAAAAAAAAPAAAAAAAAA
A8AAAAAAAAADwAAAAAAAAAGAAAAAAAAAAYAAAAAAAAABgAAAAAAAAAGAAAAAAAAAAYAAAAAAAAAB
gAAAAAAAAAGAAAAAAAAAAcAAAAAAAAABwAAAAAAAAAHAAAAAAAAAA8AAAAAAAAADwAAAAAAAAAPA
AAAAAAAAA8AAAAAAAAADwAAAAAAAAAPgAAAAAAAAA+AAAAAAAAAH4AAAAAAAAAfgAAAAAAAAB/AA
AAAAAAAP8AAAAAAAAA/4AAAAAAAAD/gAAAAAAAAf/AAAAAAAAD/8AAAAAAAAP/4AAAAAAAB//wAA
AAAAAP//gAAAAAAB///AAAAAAAP//+AAAAAAB///+AAAAAAP///8AAAAAD////+AAAAB//////AA
AA////////AP//////////////8oAAAAMAAAAGAAAAABACAAAAAAAAAkAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9SAAb/UgAW/1IAKf9SADz/UgBM/1IAWP9S
AGH/UgBo/1IAaP9SAGL/UgBZ/1IATv9SAD3/UgAq/1IAF/9SAAj/UgAA/1IAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAA/9SAB//UgBR/1IAiP9SALb/
UgDV/1IA6f9SAPT/UgD6/1IA/f9SAP//UgD//1IA//9SAP//UgD+/1IA+/9SAPX/UgDq/1IA1/9S
ALn/UgCN/1IAV/9SACP/UgAE/1IAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9SAAn/UgBF
/1IAnP9SANz/UgD6/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA+/9SAOH/UgCj/1IATf9SAA3/UgAA/1IAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AP9SAAD/UgAC/1IAO/9SAK3/UgDz/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA9v9SALb/UgBF/1IABP9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAA/1IAAP9SAAz/UgB2/1IA6f9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgDu/1IAhP9SABH/UgAA/1IAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAEf9SAJf/UgD6/1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA/P9SAKb/UgAY/1IAAP9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP9SAAD/
UgAL/1IAlv9SAP3/UgD//1IA//9SAP//UgD//1IA//9SAP//UQD//1AA//9QAP//TwD//08A//9P
AP//TwD//08A//9PAP//TwD//08A//9PAP//TwD//08A//9PAP//TwD//08A//9PAP//UAD//1EA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgCm/1IAEf9SAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAA/1IAAP9SAAD/UgBy/1IA+f9SAP//UgD//1IA//9SAP//UgD//1IA//9QAP//
XxP//3o2//98OP//gkP//4hQ//+IT///iE///4hP//+IT///iE///4hP//+IT///iE///4hP//+I
T///iE///4hQ//+HTv//ejr//2AV//9RAP//UQD//1IA//9SAP//UgD//1IA//9SAP//UgD9/1IA
hP9SAAP/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9SADb/UgDl/1IA//9SAP//UgD/
/1IA//9SAP//UQD//1UG//+QXP//1sD//9q5///Wsf//6dX///38///9+////fv///37///9+///
/fv///37///9+////fv///37///9+////fv///37///8+///9/P//93N//+YZ///WAr//1EA//9S
AP//UgD//1IA//9SAP//UgD//1IA7v9SAEb/UgAA/1IAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IA
Bv9SAKT/UgD//1IA//9SAP//UgD//1IA//9SAP//VAP//6N3///49f//+/f//96+///Ys///69j/
////////////////////////////////////////////////////////////////////////////
///////////7+f//roj//1YH//9SAP//UgD//1IA//9SAP//UgD//1IA//9SALX/UgAN/1IAAAAA
AAAAAAAAAAAAAAAAAAD/UgAA/1IAPP9SAO7/UgD//1IA//9SAP//UgD//1IA//9QAP//f0P///Pt
////////+vb//96+///Ys///69j/////////////////////////////////////////////////
////////////////////////////////////////////+PX//4pU//9QAP//UgD//1IA//9SAP//
UgD//1IA//9SAPb/UgBN/1IAAP9SAAAAAAAAAAAAAP9SAAD/UgAA/1IAj/9SAP//UgD//1IA//9S
AP//UgD//1IA//9TAv//vJz/////////////+vb//96+///Ys///69j/////////////////////
////////////////////////////////////////////////////////////////////////////
/8mw//9WBv//UgD//1IA//9SAP//UgD//1IA//9SAP//UgCj/1IABP9SAAAAAAAAAAAAAP9SAAD/
UgAX/1IA0v9SAP//UgD//1IA//9SAP//UgD//1EA//9cD///28v/////////////+vb//96+///Y
s///69j/////////////////////////////////////////////////////////////////////
/////////////////////////////+ba//9jGv//UQD//1IA//9SAP//UgD//1IA//9SAP//UgDg
/1IAI/9SAAAAAAAAAAAAAP9SAAD/UgBE/1IA9f9SAP//UgD//1IA//9SAP//UgD//1EA//9hFv//
5Nf/////////////+vb//96+///Ys///69j/////////////+PT//+LU///h0v//4dL//+HS///h
0v//4dL//+LU///p3///9vL//////////////////////////////////+3k//9qI///UAD//1IA
//9SAP//UgD//1IA//9SAP//UgD7/1IAV/9SAAD/UgAA/1IAAP9SAAD/UgB4/1IA//9SAP//UgD/
/1IA//9SAP//UgD//1EA//9hF///5Nf/////////////+vb//96+///Ys///69j/////////////
2cf//2Ud//9fE///XxP//18T//9fE///XxP//2AU//9mHv//ejz//6uE///r4v//////////////
/////////+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IAjf9SAAD/UgAA/1IA
AP9SAAL/UgCm/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////////////+vb/
/96+///Ys///69j/////////////1cL//1gK//9RAP//UQD//1EA//9RAP//UQD//1EA//9RAP//
UAD//1AA//94OP//4NH//////////////////+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IAuf9SAAj/UgAA/1IAAP9SAA7/UgDI/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA
//9hF///5Nf/////////////+vb//96+///Ys///69j/////////////1sL//1kK//9SAP//UgD/
/1MB//9UBP//VQT//1QD//9QAP//UQD//1IA//9PAP//h0////f0/////////////+3k//9qI///
UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA1/9SABf/UgAA/1IAAP9SAB3/UgDe/1IA//9S
AP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////////////+vb//96+///Ys///69j/////
////////1sL//1kK//9SAP//UAD//3Qy///GrP//ybD//8es//+jd///XhL//1EA//9RAP//Ww//
/9jG/////////////+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA6v9SACr/
UgAA/1IAAP9SAC3/UgDs/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////////
////+vb//96+///Ys///69j/////////////1sL//1kK//9SAP//TwD//4RJ///7+f//////////
///+/v//nW7//1AA//9SAP//UwH//8Gk/////////////+3k//9qI///UAD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA9f9SAD3/UgAA/1IAAP9SADv/UgD0/1IA//9SAP//UgD//1IA//9SAP//
UgD//1EA//9hF///5Nf/////////////+vb//96+///Ys///69j/////////////1sL//1kK//9S
AP//TwD//4RJ///7+f//////////////////tpP//1EA//9SAP//UwL//8On/////////////+3k
//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA+/9SAE3/UgAA/1IAAP9SAEb/UgD4
/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////////////+vb//96+///Ys///
69j/////////////1sL//1kK//9SAP//TwD//4RJ///7+f/////////////7+f//k2D//1AA//9R
AP//XhT//93N/////////////+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
/v9SAFn/UgAA/1IAAP9SAE7/UgD7/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/
////////////+vb//96+///Ys///69j/////////////1sL//1kK//9SAP//UAD//28r//+1kf//
t5X//7SR//+RXf//WQv//1EA//9PAP//lGL///v4/////////////+3k//9qI///UAD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAGL/UgAA/1IAAP9SAFT/UgD9/1IA//9SAP//UgD//1IA
//9SAP//UgD//1EA//9hF///5Nf/////////////+vb//96+///Ys///69j/////////////1sL/
/1kK//9SAP//UgD//1IA//9RAP//UQD//1EA//9QAP//UgD//1oM//+PWv//7OP/////////////
/////+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAGj/UgAA/1IAAP9S
AFT/UgD9/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////////////+vb//96+
///Ys///69j/////////////1sL//1kK//9SAP//UgD//1EA//9PAP//TwD//08A//9RAP//VAP/
/5Vj///x6////////////////////////+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAGj/UgAA/1IAAP9SAE3/UgD7/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9h
F///5Nf/////////////+vb//96+///Ys///69j/////////////1sL//1kK//9SAP//UQD//2ce
//+ZaP//mmv//49a//9jGf//UQD//1kK//+idf//+fb//////////////////+3k//9qI///UAD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAGH/UgAA/1IAAP9SAEX/UgD4/1IA//9SAP//
UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////////////+vb//96+///Ys///69j/////////
////1sL//1kK//9SAP//TwD//4RJ///7+f/////////////Cpv//Vwj//1EA//9XCf//xqv/////
/////////////+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA/f9SAFj/UgAA
/1IAAP9SADr/UgDz/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////////////
+vb//96+///Ys///69j/////////////1sL//1kK//9SAP//TwD//4RJ///7+f/////////////i
1f//YRb//1EA//9PAP//lmX//////////////////+3k//9qI///UAD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA+v9SAEz/UgAA/1IAAP9SACv/UgDr/1IA//9SAP//UgD//1IA//9SAP//UgD/
/1EA//9hF///5Nf/////////////+vb//96+///Ys///69j/////////////1sL//1kK//9SAP//
TwD//4NI///49P///Pr///j1//+0kf//VQX//1IA//9PAP//jFb///39/////////////+3k//9q
I///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA9P9SADz/UgAA/1IAAP9SABv/UgDc/1IA
//9SAP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////////////+vb//96+///Ys///69j/
////////////1sL//1kK//9SAP//UQD//2AV//+DSP//hEr//3o7//9aDf//UQD//1IA//9PAP//
pXv//////////////////+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA6P9S
ACn/UgAA/1IAAP9SAAz/UgDF/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////
////////+vb//96+///Ys///69j/////////////1sL//1kK//9SAP//UgD//1EA//9PAP//TwD/
/1AA//9RAP//UgD//08A//9lHf//3cz//////////////////+3k//9qI///UAD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA1f9SABb/UgAA/1IAAP9SAAH/UgCi/1IA//9SAP//UgD//1IA//9S
AP//UgD//1EA//9hF///5Nf/////////////+vb//96+///Ys///69j/////////////1cL//1YK
//9PAP//TwD//08A//9PAP//TwD//08A//9PAP//UwL//24q///Hrf//////////////////////
/+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IAtf9SAAb/UgAA/1IAAP9SAAD/
UgBz/1IA//9SAP//UgD//1IA//9SAP//UgD//1EA//9hF///5Nf/////////////+vb//96+///Y
s///69j/////////////5tr//5pq//+VY///lWP//5Vj//+VY///lWP//5Zk//+hdP//vp///+rg
//z++//i89b/3/LS//v9+f///////+3k//9qI///UAD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IAiP9SAAD/UgAAAAAAAP9SAAD/UgA//1IA8/9SAP//UgD//1IA//9SAP//UgD//1EA//9hFv//
5Nb/////////////+vb//96+///Ys///69j/////////////////////////////////////////
/////////////////////////////7Phlf9avRj/V7wU/6jchf/9//7//+3k//9pIv//UAD//1IA
//9SAP//UgD//1IA//9SAP//UgD6/1IAUv9SAAD/UgAAAAAAAP9SAAD/UgAU/1IAzf9SAP//UgD/
/1IA//9SAP//UgD//1EA//9cDv//2sj/////////////+vb//96+///Ys///69j/////////////
////////////////////////////////////////////////////8vrs/2rDMP9GtQD/RrUA/2C/
Iv/q+OT//+XZ//9iGP//UQD//1IA//9SAP//UgD//1IA//9SAP//UgDc/1IAH/9SAAAAAAAAAAAA
AP9SAAD/UgAA/1IAh/9SAP//UgD//1IA//9SAP//UgD//1IA//9SAf//t5X/////////////+vb/
/96+///Ys///69j/////////////////////////////////////////////////////////////
////9vzz/3nJRP9EtAD/RLQA/23EM//w/O7//8Wq//9VBf//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgCb/1IAAv9SAAAAAAAAAAAAAAAAAAD/UgAA/1IANf9SAOr/UgD//1IA//9SAP//UgD//1IA
//9QAP//eTr//+/o////////+vb//96+///Ys///69j/////////////////////////////////
/////////////////////////////////////9fvxv+DzVH/f8xL/87svP//9fH//4RK//9QAP//
UgD//1IA//9SAP//UgD//1IA//9SAPL/UgBF/1IAAP9SAAAAAAAAAAAAAAAAAAD/UgAA/1IABP9S
AJr/UgD//1IA//9SAP//UgD//1IA//9SAP//UgH//5ho///07///+/f//96+///YtP//69j/////
///////////////////////////////////////////////////////////////////////7/vr/
+v/7///49P//pHn//1QE//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAKz/UgAJ/1IAAAAAAAAA
AAAAAAAAAAAAAAD/UgAA/1IAAP9SAC7/UgDe/1IA//9SAP//UgD//1IA//9SAP//UgD//1MD//+E
S///y7D//9az///TrP//5c////n2///49f//+PX///j1///49f//+PX///j1///49f//+PX///j1
///49f//+PX///j1///49P//8Or//9K9//+MVf//VQb//1EA//9SAP//UgD//1IA//9SAP//UgD/
/1IA6P9SADz/UgAA/1IAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/1IAAP9SAAD/UgBl/1IA9v9SAP//
UgD//1IA//9SAP//UgD//1IA//9QAP//Wgz//3Ap//9yK///dzT//3w9//97Pf//ez3//3s9//97
Pf//ez3//3s9//97Pf//ez3//3s9//97Pf//ez3//3s9//96PP//byr//1oM//9QAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD6/1IAd/9SAAH/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAP9SAAD/UgAH/1IAh/9SAPv/UgD//1IA//9SAP//UgD//1IA//9SAP//UQD//1AA//9QAP//
UAD//08A//9QAP//UAD//1AA//9QAP//UAD//1AA//9QAP//UAD//1AA//9QAP//UAD//1AA//9Q
AP//UAD//1EA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP3/UgCX/1IADP9SAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IADP9SAIf/UgD2/1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA+f9S
AJb/UgAR/1IAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/1IA
AP9SAAf/UgBk/1IA3/9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//
UgD//1IA//9SAP//UgDm/1IAcv9SAAv/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAP9SAAD/UgAB/1IALf9SAJr/UgDr/1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA7/9SAKT/UgA1/1IAAv9SAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/1IAAP9S
AAX/UgA0/1IAiP9SAM7/UgD0/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA
//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA9v9SANP/UgCP/1IAO/9SAAf/UgAA
/1IAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAf9SABT/UgA//1IAdP9SAKL/UgDF/1IA3P9S
AOv/UgDz/1IA+P9SAPv/UgD9/1IA/f9SAPv/UgD4/1IA9P9SAOz/UgDe/1IAyP9SAKb/UgB4/1IA
RP9SABf/UgAB/1IAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/
UgAA/1IAAP9SAAL/UgAM/1IAG/9SACz/UgA6/1IARf9SAE3/UgBU/1IAVP9SAE7/UgBG/1IAO/9S
AC3/UgAd/1IADv9SAAP/UgAA/1IAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA////////AAD//gAAf/8A
AP/wAAAP/wAA/8AAAAP/AAD/AAAAAP8AAP4AAAAAfwAA/AAAAAA/AAD4AAAAAB8AAPAAAAAADwAA
8AAAAAAPAADgAAAAAAcAAOAAAAAABwAA4AAAAAADAADAAAAAAAMAAMAAAAAAAwAAwAAAAAADAACA
AAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAA
AAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAA
AAABAACAAAAAAAEAAMAAAAAAAwAAwAAAAAADAADAAAAAAAMAAOAAAAAAAwAA4AAAAAAHAADgAAAA
AAcAAPAAAAAADwAA+AAAAAAPAAD4AAAAAB8AAPwAAAAAPwAA/gAAAAB/AAD/AAAAAP8AAP/AAAAD
/wAA//AAAA//AAD//wAA//8AAP///////wAAKAAAACAAAABAAAAAAQAgAAAAAAAAEAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IA
AP9SAAX/UgAO/1IAFP9SABn/UgAZ/1IAFP9SAA7/UgAG/1IAAP9SAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/1IAAP9SAAD/
UgAN/1IANv9SAGf/UgCS/1IAsP9SAMT/UgDO/1IA1P9SANT/UgDO/1IAxP9SALL/UgCU/1IAav9S
ADn/UgAP/1IAAP9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/1IA
AP9SAAD/UgAW/1IAaf9SAMD/UgDv/1IA/v9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD/
/1IA//9SAP//UgD+/1IA8f9SAMT/UgBv/1IAGf9SAAD/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAP9SAAD/UgAB/1IAQ/9SAMT/UgD8/1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP3/UgDK/1IAS/9SAAL/UgAAAAAA
AAAAAAAAAAAAAAAAAAAAAAD/UgAA/1IAAP9SAFj/UgDn/1IA//9SAP//UgD//1EA//9QAP//UAD/
/1AA//9QAP//UAD//1AA//9QAP//UAD//1AA//9QAP//UAD//1AA//9RAP//UgD//1IA//9SAP//
UgDr/1IAYv9SAAL/UgAAAAAAAAAAAAAAAAAA/1IAAP9SAAD/UgBB/1IA5f9SAP//UgD//1IA//9Q
AP//XRD//3Ep//92Mf//ez3//3s9//97Pf//ez3//3s9//97Pf//ez3//3s9//98Pf//dTP//10R
//9QAP//UgD//1IA//9SAP//UgDr/1IAS/9SAAD/UgAAAAAAAAAAAAD/UgAA/1IAE/9SAL//UgD/
/1IA//9SAP//UQD//31A///QuP//1rP//+DF///49P//+PX///j1///49f//+PX///j1///49f//
+PX///j1///18P//18T//4NI//9RAP//UgD//1IA//9SAP//UgDJ/1IAGv9SAAAAAAAA/1IAAP9S
AAD/UgBi/1IA+/9SAP//UgD//1AA//9tKP//5Nj///z4///dvf//5s7////+////////////////
////////////////////////////////////////6d///3Mx//9QAP//UgD//1IA//9SAP7/UgBv
/1IAAP9SAAD/UgAA/1IACv9SALj/UgD//1IA//9SAP//UAD//6J3////////+vb//929///mzf//
//7/////////////////////////////////////////////////////////////rIT//1AA//9S
AP//UgD//1IA//9SAMT/UgAP/1IAAP9SAAD/UgAu/1IA6v9SAP//UgD//1IA//9RAP//upn/////
///69v//3b3//+bN////////+vf//+ba///k1///5Nf//+TX///m2v//8er///39////////////
///////Dpv//UwL//1IA//9SAP//UgD//1IA8P9SADn/UgAA/1IAAP9SAF3/UgD+/1IA//9SAP//
UgD//1IA//+8nP////////r2///dvf//5s3////////g0v//ayX//2EW//9hFv//YRb//2MY//9w
LP//oHP//+zj/////////////8Wp//9TAv//UgD//1IA//9SAP//UgD//1IAav9SAAD/UgAA/1IA
hv9SAP//UgD//1IA//9SAP//UgD//7yc////////+vb//929///mzf///////93N//9cEP//UAD/
/1QE//9YCf//Vgb//08A//9PAP//jVj///j1////////xan//1MC//9SAP//UgD//1IA//9SAP//
UgCU/1IAAP9SAAL/UgCl/1IA//9SAP//UgD//1IA//9SAP//vJz////////69v//3b3//+bN////
////3c3//10Q//9PAP//lGH//9jF///Quf//h07//1AA//9cEP//28r////////Fqf//UwL//1IA
//9SAP//UgD//1IA//9SALL/UgAG/1IACP9SALn/UgD//1IA//9SAP//UgD//1IA//+8nP//////
//r2///dvf//5s3////////dzf//XRD//08A//+pgP/////////////Gq///VAP//1cI///RvP//
/////8Wp//9TAv//UgD//1IA//9SAP//UgD//1IAxP9SAA7/UgAO/1IAxP9SAP//UgD//1IA//9S
AP//UgD//7yc////////+vb//929///mzf///////93N//9dEP//TwD//6F0///y7P//7OP//51v
//9PAP//aCL//+jd////////xan//1MC//9SAP//UgD//1IA//9SAP//UgDO/1IAFP9SABH/UgDK
/1IA//9SAP//UgD//1IA//9SAP//vJz////////69v//3b3//+bN////////3c3//10Q//9RAP//
XxP//20n//9oIP//Vgb//2Uc//+8nf////7////////Fqf//UwL//1IA//9SAP//UgD//1IA//9S
ANT/UgAZ/1IAEf9SAMr/UgD//1IA//9SAP//UgD//1IA//+8nP////////r2///dvf//5s3/////
///dzf//XRD//1EA//9ZCv//YBX//1kL//9SAv//l2b///by/////////////8Wp//9TAv//UgD/
/1IA//9SAP//UgD//1IA1P9SABn/UgAN/1IAw/9SAP//UgD//1IA//9SAP//UgD//7yc////////
+vb//929///mzf///////93N//9dEP//TwD//5ts///n2///0bz//2wn//9UBP//tZL/////////
////xan//1MC//9SAP//UgD//1IA//9SAP//UgDO/1IAFP9SAAj/UgC4/1IA//9SAP//UgD//1IA
//9SAP//vJz////////69v//3b3//+bN////////3c3//10Q//9PAP//qYD////////69///gkf/
/0wA//+CSP//+vj////////Fqf//UwL//1IA//9SAP//UgD//1IA//9SAMP/UgAO/1IAAv9SAKP/
UgD//1IA//9SAP//UgD//1IA//+8nP////////r2///dvf//5s3////////dzf//XRD//1AA//99
QP//qoL//5Vj//9bDf//TgD//4lS///8+////////8Wp//9TAv//UgD//1IA//9SAP//UgD//1IA
sP9SAAX/UgAA/1IAhP9SAP//UgD//1IA//9SAP//UgD//7yc////////+vb//929///mzf//////
/93N//9aEP//TwD//04A//9NAP//TQD//04A//9eE///yK//////////////xan//1MC//9SAP//
UgD//1IA//9SAP//UgCS/1IAAP9SAAD/UgBa/1IA/f9SAP//UgD//1IA//9SAP//vJz////////6
9v//3b3//+bN////////59v//4tV//+DSP//hEn//4RJ//+FTP//mWn//9G8/+v24f/p9uH//v//
///Fqf//UwL//1IA//9SAP//UgD//1IA//9SAGf/UgAA/1IAAP9SACz/UgDo/1IA//9SAP//UgD/
/1EA//+5mP////////r2///dvf//5s3////+///+/v//+/r///v5///7+f//+/n///z6///////h
89X/a8Qw/2fCKf/a89D//8Oo//9TAf//UgD//1IA//9SAP//UgDv/1IANv9SAAD/UgAA/1IACP9S
ALT/UgD//1IA//9SAP//UAD//6Bz////////+vb//929///mzf////7/////////////////////
/////////////////8/svP9OuAr/SrcF/8bqsv//qoT//1AA//9SAP//UgD//1IA//9SAL//UgAN
/1IAAP9SAAD/UgAA/1IAXP9SAPr/UgD//1IA//9RAP//aiP//+DS///8+P//3b3//+bO/////v//
////////////////////////////////////+Pz1/7fjm/+z5Jn/9eLN//9wLP//UAD//1IA//9S
AP//UgD9/1IAaf9SAAD/UgAAAAAAAP9SAAD/UgAQ/1IAuf9SAP//UgD//1IA//9RAP//dzf//8mt
///Tr///3MH///Tu///07///9O////Tv///07///9O////Tv///07///9PD///Hs///QvP//fD//
/1EA//9SAP//UgD//1IA//9SAMP/UgAW/1IAAAAAAAAAAAAA/1IAAP9SAAD/UgA6/1IA4P9SAP//
UgD//1IA//9QAP//WQv//2si//9vKP//dDL//3Qy//90Mv//dDL//3Qy//90Mv//dDL//3Qy//90
Mv//bin//1oM//9QAP//UgD//1IA//9SAP//UgDm/1IAQ/9SAAD/UgAAAAAAAAAAAAAAAAAA/1IA
AP9SAAD/UgBO/1IA4P9SAP//UgD//1IA//9SAP//UAD//1AA//9QAP//UAD//1AA//9QAP//UAD/
/1AA//9QAP//UAD//1AA//9QAP//UQD//1IA//9SAP//UgD//1IA5v9SAFj/UgAB/1IAAAAAAAAA
AAAAAAAAAAAAAAAAAAAA/1IAAP9SAAD/UgA5/1IAuf9SAPr/UgD//1IA//9SAP//UgD//1IA//9S
AP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA+/9SAMD/UgBA/1IA
Af9SAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/1IAAP9SAAD/UgAQ/1IAXP9SALT/UgDp
/1IA/f9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD//1IA//9SAP//UgD9/1IA6/9SALn/
UgBi/1IAE/9SAAD/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP9S
AAD/UgAA/1IACP9SACv/UgBa/1IAhP9SAKT/UgC4/1IAw/9SAMr/UgDK/1IAxP9SALn/UgCl/1IA
h/9SAF3/UgAu/1IACv9SAAD/UgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP9SAAD/UgAA/1IAAv9SAAj/UgAN/1IAEf9SABH/
UgAO/1IACP9SAAL/UgAA/1IAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAD/4Af//wAAf/wAAD/wAAAP4AAAB+AAAAfAAAADwAAAA4AAAAGAAAABgAAAAYAAAAEAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAAGAAAABgAAAAYAAAAHAAAADwAAAA+AAAAfwAAAH
8AAAD/wAAD//AAD///AP/ygAAAAQAAAAIAAAAAEAIAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAP9SAAD/UgAD/1IAI/9SAFL/UgB1/1IAhf9SAIX/UgB2/1IAVP9SACT/UgAD/1IAAAAA
AAAAAAAA/1IAAP9SAAD/UgAc/1IAiv9RANv/UAD3/1AA/v9QAP//UAD//1AA/v9QAPf/UQDc/1IA
jv9SAB//UgAA/1IAAP9SAAD/UgAc/1IAuv9RAP//Wgz//2si//9wLP//cC3//3At//9xLf//bir/
/1sN//9RAP//UgC//1IAH/9SAAD/UgAB/1IAh/9RAP//YBT//7+e///bvv//8Oj///Pu///07v//
8+7///Lr///Gq///YRf//1EA//9SAI7/UgAC/1IAIP9SANf/TwD//4VL///27///58////n1///q
4P//59z//+zj///8+v///Pv//4lR//9PAP//UgDb/1IAJf9SAE3/UgD0/08A//+NV///+PP//+jQ
///l1///cjD//2wn//9vK///oXT///j1//+RXf//TwD//1IA9/9SAFT/UgBt/1IA/f9PAP//jVf/
//jz///o0f//4dP//2Qc//+5mf//u5v//2Me///i1P//k1///08A//9SAP7/UgB1/1IAff9SAP//
TwD//41X///48///6NH//+LT//9kGv//k1///5Fd//+FS///8uv//5Je//9PAP//UgD//1IAhf9S
AH3/UgD//08A//+NV///+PP//+jR///i0///Yxr//4xW//9+Qf//oXT///38//+RXf//TwD//1IA
//9SAIX/UgBt/1IA/f9PAP//jVf///jz///o0f//4dP//2Ib//+qgv//lGL//3U3///18f//kV7/
/08A//9SAP7/UgB0/1IAS/9SAPT/TwD//41X///48///59D//+fb//+BRf//dTT//3o8//O4jf/z
+ez//5Fd//9PAP//UgD2/1IAUv9SAB//UgDV/08A//+ESv//9e7//+fP///7+P//9vL///Xw///4
9v+m3YT/odh5//+JUf//TwD//1IA2v9SACP/UgAA/1IAhP9RAP//XxP//7uZ///Yu///7uX///Dp
///w6f//8Or/5OTB/+O3fv//YBX//1EA//9SAIr/UgAB/1IAAP9SABn/UgC2/1EA//9YCv//aB7/
/20n//9tKP//bSj//20o//9sJ///Wg3//1EA//9SALr/UgAd/1IAAP9SAAD/UgAA/1IAGf9SAIT/
UQDW/1EA9P9QAP3/UAD//1AA//9QAP3/UAD1/1EA2P9SAIf/UgAc/1IAAP9SAAAAAAAAAAAAAP9S
AAD/UgAC/1IAHv9SAEz/UgBt/1IAff9SAH3/UgBu/1IATf9SACD/UgAC/1IAAAAAAAAAAAAA4AcA
AMADAACAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIABAADAAwAA
4AcAAA==
#END_ICON_B64
