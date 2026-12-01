param([string]$SdkPath = '')
$ErrorActionPreference = 'Stop'
$taskRoot = $PSScriptRoot
if (-not $SdkPath) {
    $taskSdkCandidates = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android/Sdk'), 'D:/apps/Android/Sdk')
    $SdkPath = $taskSdkCandidates | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'platform-tools/adb.exe')) } | Select-Object -First 1
}
if (-not $SdkPath -or -not (Test-Path -LiteralPath (Join-Path $SdkPath 'platform-tools/adb.exe'))) {
    throw 'Android SDK not found. Complete Android Studio first-run setup, or pass -SdkPath with the SDK directory.'
}
if (-not (Test-Path -LiteralPath (Join-Path $SdkPath 'build-tools'))) { throw 'Install Android SDK Build-Tools using Android Studio SDK Manager.' }
$taskJava = 'C:/Program Files/Microsoft/jdk-17.0.11.9-hotspot'
if (-not (Test-Path -LiteralPath (Join-Path $taskJava 'bin/java.exe'))) { $taskJava = 'D:/apps/Android/studio/jbr' }
if (-not (Test-Path -LiteralPath (Join-Path $taskJava 'bin/java.exe'))) { throw 'Java SDK not found.' }
$taskEngineRoot = Join-Path $taskRoot 'tools/godot'
$taskEngine = Get-ChildItem -LiteralPath $taskEngineRoot -Filter '*console.exe' | Select-Object -First 1
if (-not $taskEngine) { throw 'Project build engine is missing in tools/godot.' }
foreach ($taskName in @('android_debug.apk', 'android_release.apk')) {
    if (-not (Test-Path -LiteralPath (Join-Path $taskRoot ('tools/templates/' + $taskName)))) {
        throw 'Android export templates are missing. Run node tools/fetch-android-templates.mjs first.'
    }
}
# Self-contained editor settings remain inside this project, without changing the user editor.
Set-Content -LiteralPath (Join-Path $taskEngineRoot '_sc_') -Value '' -Encoding utf8
$taskConfig = Join-Path $taskEngineRoot 'editor_data'
New-Item -ItemType Directory -Path $taskConfig -Force | Out-Null
$taskConfigJava = $taskJava.Replace('\','/')
$taskConfigSdk = $SdkPath.Replace('\','/')
$taskKeyPath = (Join-Path $taskRoot 'tools/debug.keystore').Replace('\','/')
if (-not (Test-Path -LiteralPath $taskKeyPath)) {
    & (Join-Path $taskJava 'bin/keytool.exe') -genkeypair -keystore $taskKeyPath -alias androiddebugkey -storepass android -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=Last World Debug,O=Development,C=CN'
    if ($LASTEXITCODE -ne 0) { throw 'Debug signing key generation failed.' }
}
$taskEditorSettings = @"
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$taskConfigJava"
export/android/android_sdk_path = "$taskConfigSdk"
export/android/debug_keystore = "$taskKeyPath"
"@
Set-Content -LiteralPath (Join-Path $taskConfig 'editor_settings-4.7.tres') -Value $taskEditorSettings -Encoding utf8
$env:GODOT_ANDROID_KEYSTORE_DEBUG_PATH = $taskKeyPath
$env:GODOT_ANDROID_KEYSTORE_DEBUG_USER = 'androiddebugkey'
$env:GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD = 'android'
$taskGamePath = Join-Path $taskRoot 'game'
$taskPresetsPath = Join-Path $taskGamePath 'export_presets.cfg'
$taskPresets = Get-Content -LiteralPath $taskPresetsPath -Raw
foreach ($taskMode in @('debug','release')) {
    $taskTemplate = (Join-Path $taskRoot ('tools/templates/android_' + $taskMode + '.apk')).Replace('\','/')
    $taskPresets = $taskPresets -replace ('custom_template/' + $taskMode + '="[^"]*"'), ('custom_template/' + $taskMode + '="' + $taskTemplate + '"')
}
Set-Content -LiteralPath $taskPresetsPath -Value $taskPresets -Encoding utf8
$taskExports = Join-Path $taskRoot 'exports'
New-Item -ItemType Directory -Path $taskExports -Force | Out-Null
& $taskEngine.FullName --headless --path $taskGamePath --import
if ($LASTEXITCODE -ne 0) { throw 'Godot import failed.' }
& $taskEngine.FullName --headless --path $taskGamePath --export-debug Android (Join-Path $taskExports 'LastWorld-android-debug.apk')
if ($LASTEXITCODE -ne 0) { throw 'Android export failed. Inspect the error above.' }
Write-Output (Join-Path $taskExports 'LastWorld-android-debug.apk')
