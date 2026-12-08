$ErrorActionPreference = 'Stop'

function Get-VerifiedFile($Url, $Path, $Sha256) {
    if ((Test-Path -LiteralPath $Path -PathType Leaf) -and
        ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Sha256)) {
        return
    }

    $partial = "$Path.download-$([guid]::NewGuid())"
    $curl = Get-Command curl.exe -CommandType Application -ErrorAction SilentlyContinue
    try {
        $downloaded = $false
        if ($curl) {
            & $curl.Source -fL --retry 2 --retry-delay 2 --connect-timeout 15 --max-time 300 -o $partial $Url
            $downloaded = $LASTEXITCODE -eq 0
        }
        if (-not $downloaded) {
            Write-Host 'Trying the Windows downloader...'
            $ProgressPreference = 'SilentlyContinue'
            Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $partial -TimeoutSec 300
        }
        if ((Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash -ne $Sha256) {
            throw "The download for $(Split-Path -Leaf $Path) did not match the expected file."
        }

        # Keep the old file until its replacement has passed verification.
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            [System.IO.File]::Replace($partial, $Path, [NullString]::Value)
        } else {
            [System.IO.File]::Move($partial, $Path)
        }
    } finally {
        if (Test-Path -LiteralPath $partial) {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
        }
    }
}

function Find-Python($Executable, [string[]]$PythonArgs = @()) {
    if (-not $Executable -or -not (Test-Path -LiteralPath $Executable -PathType Leaf)) {
        return
    }

    # Ignore output from broken launchers and require the regular Windows x64 build.
    $probe = "import sys, sysconfig; sys.exit(1) if sys.version_info[:2] != (3, 13) or sysconfig.get_platform() != 'win-amd64' or sysconfig.get_config_var('Py_GIL_DISABLED') else print(sys.executable)"
    $ErrorActionPreference = 'Continue'
    $path = & $Executable @PythonArgs -I -c $probe 2>$null | Select-Object -Last 1
    if ($LASTEXITCODE -eq 0 -and $path -and (Test-Path -LiteralPath $path -PathType Leaf)) {
        return $path
    }
}

function Test-KavachPackages($Python) {
    $ErrorActionPreference = 'Continue'
    & $Python -I -c 'import numpy, onnxruntime, sentencepiece' 2>$null | Out-Null
    return $LASTEXITCODE -eq 0
}

$phase = 'Opening the project folder'
$helpText = 'Extract the entire ZIP into a folder you own, then run setup-windows.cmd from that folder.'
$installerFolder = $null

try {
    Set-Location -LiteralPath $PSScriptRoot
    foreach ($file in 'main.py', 'backend.py', 'requirements.txt') {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
            throw "The project file $file is missing."
        }
    }

    $architecture = $env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) { $architecture = $env:PROCESSOR_ARCHITEW6432 }
    if ($architecture -ne 'AMD64') {
        $helpText = 'Use a 64-bit Windows laptop with an Intel or AMD processor.'
        throw "This setup requires x64 Windows. Windows reported $architecture."
    }

    # Enable TLS 1.2 for the fallback downloader on older Windows defaults.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $env:PYTHON_MANAGER_AUTOMATIC_INSTALL = 'false'
    $venvPath = Join-Path $PSScriptRoot '.venv-windows'
    $venvPython = Join-Path $venvPath 'Scripts\python.exe'

    $phase = '1 of 4 - Finding or installing Python'
    $helpText = 'Check your internet connection. If Python installation is blocked, use the manual route in README.md.'
    Write-Host $phase
    if (-not (Find-Python $venvPython)) {
        $target = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python313'
        $python = Find-Python (Join-Path $target 'python.exe')
        if (-not $python) {
            $launcher = Get-Command py.exe -CommandType Application -ErrorAction SilentlyContinue
            if ($launcher) {
                $python = Find-Python $launcher.Source @('-3.13')
            }
        }
        if (-not $python) {
            $command = Get-Command python.exe -CommandType Application -ErrorAction SilentlyContinue
            if ($command -and $command.Source -notlike '*\Microsoft\WindowsApps\*') {
                $python = Find-Python $command.Source
            }
        }
        if (-not $python) {
            Write-Host 'Downloading Python 3.13 for your Windows account...'
            $installerFolder = Join-Path ([System.IO.Path]::GetTempPath()) "scam-detector-$([guid]::NewGuid())"
            New-Item -ItemType Directory -Path $installerFolder | Out-Null
            $installer = Join-Path $installerFolder 'python-3.13.16-amd64.exe'
            Get-VerifiedFile 'https://www.python.org/ftp/python/3.13.16/python-3.13.16-amd64.exe' `
                $installer 'fb4f9f5d438b2396da0086dc70b935c530cb578e37adc6d354f7ad2037fee83b'

            Write-Host 'Installing Python for this Windows account...'
            $arguments = '/passive InstallAllUsers=0 Include_launcher=0 Include_test=0 Include_pip=1 PrependPath=0 Shortcuts=0 TargetDir="{0}"' -f $target
            $installation = Start-Process -FilePath $installer -ArgumentList $arguments -Wait -PassThru
            if ($installation.ExitCode -in 1641, 3010) {
                $helpText = 'Restart Windows, then double-click setup-windows.cmd again.'
                throw 'The Python installer requested a restart.'
            }
            if ($installation.ExitCode -ne 0) {
                throw "The Python installer returned exit code $($installation.ExitCode)."
            }
            $python = Find-Python (Join-Path $target 'python.exe')
            if (-not $python) {
                throw 'The installed Python could not be opened.'
            }
        }
    }

    $phase = '2 of 4 - Setting up the Python packages'
    $helpText = 'Check your connection and disk space, then run setup-windows.cmd again. If Windows reports a missing DLL, see README.md.'
    Write-Host $phase
    if (-not (Find-Python $venvPython)) {
        if (Test-Path -LiteralPath $venvPath) {
            $backup = "$venvPath.backup-$([guid]::NewGuid())"
            Move-Item -LiteralPath $venvPath -Destination $backup
            Write-Host "Saved the old Python folder as $(Split-Path -Leaf $backup)."
        }
        & $python -I -m venv --without-pip $venvPath
        if ($LASTEXITCODE -ne 0 -or -not (Find-Python $venvPython)) {
            throw 'The project Python folder could not be created.'
        }
    }

    & $venvPython -I -c "import importlib.util, sys; sys.exit(importlib.util.find_spec('pip') is None)"
    if ($LASTEXITCODE -ne 0) {
        & $venvPython -I -m ensurepip --upgrade
        if ($LASTEXITCODE -ne 0) { throw 'Python could not install its package manager.' }
    }
    & $venvPython -I -m pip --disable-pip-version-check --no-input install --only-binary=:all: --retries 3 --timeout 30 -r requirements.txt
    if ($LASTEXITCODE -ne 0) { throw 'The required Python packages could not be installed.' }
    if (-not (Test-KavachPackages $venvPython)) {
        Write-Host 'A Python package could not load. Trying one repair...'
        & $venvPython -I -m pip --disable-pip-version-check --no-input install --force-reinstall --only-binary=:all: --retries 3 --timeout 30 -r requirements.txt
        if ($LASTEXITCODE -ne 0) { throw 'Package repair failed.' }
        if (-not (Test-KavachPackages $venvPython)) {
            throw 'Windows could not load a required Python package after repair.'
        }
    }

    $phase = '3 of 4 - Checking the detector files'
    $helpText = 'Check your internet connection and disk space. If a network blocks Hugging Face, try another connection and run the launcher again.'
    Write-Host $phase
    $modelDir = Join-Path $PSScriptRoot 'models'
    New-Item -ItemType Directory -Path $modelDir -Force | Out-Null
    $modelUrl = 'https://huggingface.co/shravan37/kavach-scam-classifier/resolve/7c0d799f65e9768e6045762a81ce78559d3e4e57'
    Get-VerifiedFile "$modelUrl/kavach.int8.onnx" (Join-Path $modelDir 'kavach.int8.onnx') `
        '787bfa5e7e08d37a7db990f500adc8b183997bfb05ed2b0b0aa2857b0881730b'
    Get-VerifiedFile "$modelUrl/sentencepiece.bpe.model" (Join-Path $modelDir 'sentencepiece.bpe.model') `
        'cfc8146abe2a0488e9e2a0c56de7952f7c11ab059eca145a0a727afce0db2865'

    $phase = '4 of 4 - Starting the detector'
    $helpText = 'Run setup-windows.cmd again. If the detector still cannot open, share the error text with the person who gave you the project.'
    Write-Host $phase
    Write-Host 'Paste one message and press Enter. Type exit to finish.'
    Write-Host
    $env:SCAM_BACKEND = 'kavach'
    & $venvPython main.py
    if ($LASTEXITCODE -ne 0) { throw "The detector closed with exit code $LASTEXITCODE." }
    exit 0
} catch {
    Write-Host
    Write-Host "Stopped at: $phase" -ForegroundColor Red
    Write-Host $_.Exception.Message
    Write-Host $helpText
    exit 1
} finally {
    if ($installerFolder -and (Test-Path -LiteralPath $installerFolder)) {
        Remove-Item -LiteralPath $installerFolder -Recurse -Force -ErrorAction SilentlyContinue
    }
}
