<powershell>
# Inject S3 bucket name file if provided by Terraform
if ("${s3_bucket_name}" -ne "") {
  try {
    New-Item -Path 'C:\ProgramData\s3-bucket-name.txt' -ItemType File -Value '${s3_bucket_name}' -Force | Out-Null
  } catch {
    Write-Output "Failed to write s3-bucket-name file: $_"
  }
}

# User data script for Windows EC2 to install Chocolatey and common software
# Logs will be written to C:\ProgramData\EC2-Windows-Init\userdata.log

$LogPath = "C:\ProgramData\EC2-Windows-Init"
if (-not (Test-Path $LogPath)) { New-Item -Path $LogPath -ItemType Directory -Force }
$Transcript = "$LogPath\userdata.log"
Start-Transcript -Path $Transcript -Force

try {
  Write-Output "Starting userdata script at $(Get-Date)"

  # Allow TLS 1.2 for downloads
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

  # Install Chocolatey (if not present)
  if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
    Write-Output "Installing Chocolatey..."
    Set-ExecutionPolicy Bypass -Scope Process -Force
    $chocoScript = "https://chocolatey.org/install.ps1"
    Invoke-Expression ((New-Object System.Net.WebClient).DownloadString($chocoScript))
  } else {
    Write-Output "Chocolatey already installed"
  }

  # Ensure choco commands do not prompt
  choco feature enable -n allowGlobalConfirmation | Out-Null

  # Update Chocolatey itself
  choco upgrade chocolatey -y | Out-Null

  # Install selected packages
  $packages = @(
    'git',
    'googlechrome',
    'vscode',
    'python',
    'awscli',
    'microsoft-windows-terminal'
  )

  foreach ($p in $packages) {
    Write-Output "Installing $p"
    choco install $p -y --no-progress | Out-Null
  }

  # Install Cygwin with a small default toolset; edit $cygwinPackages to add more
    $cygwinPackages = "curl,wget,tar,zsh,git,sed,less,vim"
  Write-Output "Installing cygwin with packages $cygwinPackages"
  choco install cygwin -y --no-progress --params "/InstallDir:C:\cygwin64 /Packages:$cygwinPackages" | Out-Null

    # Install oh-my-zsh inside Cygwin (unattended)
    $cygwinRoot = 'C:\cygwin64'
    $cygwinBash = Join-Path $cygwinRoot 'bin\bash.exe'
    if (Test-Path $cygwinBash) {
      Write-Output "Installing oh-my-zsh in Cygwin"
      # Download and run oh-my-zsh installer
      & $cygwinBash -lc 'cd ~ && curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh -o install-omz.sh && ZSH=/home/Administrator/.oh-my-zsh RUNZSH=no CHSH=no sh install-omz.sh && rm install-omz.sh' 2>$null | Out-Null

      # Set zsh as the default shell for Administrator inside Cygwin
      & $cygwinBash -lc 'mkpasswd -l > /etc/passwd' 2>$null | Out-Null
      & $cygwinBash -lc "sed -i 's#\(^Administrator:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:\).*#\1/bin/zsh#' /etc/passwd" 2>$null | Out-Null
    } else {
      Write-Warning "Cygwin bash not found; skipped oh-my-zsh install"
    }
  # Install S3 mount dependencies: WinFsp, rclone, and NSSM (for running rclone mount as a service)
  Write-Output "Installing S3 mount dependencies (winfsp, rclone, nssm)"
  choco install winfsp -y --no-progress | Out-Null
  choco install rclone -y --no-progress | Out-Null
  choco install nssm -y --no-progress | Out-Null

  # Create a helper to mount S3 using rclone. To auto-mount at boot, write your bucket
  # name into C:\ProgramData\s3-bucket-name.txt (just the bucket name, e.g. my-bucket).
  $mountHelperPath = 'C:\ProgramData\mount-s3.ps1'
  $bucketFile = 'C:\ProgramData\s3-bucket-name.txt'
  $rcloneConfigDir = 'C:\ProgramData\rclone'
  $rcloneConfig = Join-Path $rcloneConfigDir 'rclone.conf'
  $mountDrive = 'X:'

  $mountScript = @"
`$bucketFile = '$bucketFile'
`$configPath = '$rcloneConfig'
`$mountDrive = '$mountDrive'

if (Test-Path `$bucketFile) {
  `$bucket = (Get-Content `$bucketFile -Raw).Trim()
  if ([string]::IsNullOrWhiteSpace(`$bucket)) {
    Write-Output "s3 bucket file is empty; skipping mount"
    exit 0
  }

  New-Item -Path (Split-Path `$configPath) -ItemType Directory -Force | Out-Null

  # Minimal rclone config that uses the instance IAM role (env_auth)
  `$conf = "[s3remote]`n type = s3`n provider = AWS`n env_auth = true`n"
  `$conf | Out-File -FilePath `$configPath -Encoding ascii -Force

  # Find rclone and nssm paths
  `$rcloneExe = (Get-Command rclone.exe -ErrorAction SilentlyContinue).Source
  `$nssmExe = (Get-Command nssm.exe -ErrorAction SilentlyContinue).Source

  if (-not `$rcloneExe) { Write-Output "rclone not found in PATH; mount skipped"; exit 0 }
  if (-not `$nssmExe)  { Write-Output "nssm not found in PATH; mount skipped"; exit 0 }

  # Install or update NSSM service to run rclone mount
  & `$nssmExe remove rclone-mount confirm 2>`$null | Out-Null
  & `$nssmExe install rclone-mount `$rcloneExe "mount" "s3remote:`$bucket" `$mountDrive "--vfs-cache-mode" "full" "--config" `$configPath
  & `$nssmExe set rclone-mount Start SERVICE_AUTO_START
  & `$nssmExe start rclone-mount
  Write-Output "Attempted to start rclone mount service for bucket `$bucket"
} else {
  Write-Output "No bucket file found at $bucketFile; mount helper created. To auto-mount, create the file with the bucket name."
}
"@

  New-Item -Path (Split-Path $mountHelperPath) -ItemType Directory -Force -ErrorAction SilentlyContinue | Out-Null
  $mountScript | Out-File -FilePath $mountHelperPath -Encoding ascii -Force
  # Attempt to run the mount helper now (if bucket file present)
  & powershell -ExecutionPolicy Bypass -File $mountHelperPath

  # Install .NET 8 using Microsoft's official installer script (recommended)
  function Get-DotNetMajorVersion {
    try { (& dotnet --version) -split '\.' | Select-Object -First 1 } catch { return 0 }
  }

  if ([int](Get-DotNetMajorVersion) -lt 8) {
    Write-Output "Installing .NET 8 via official installer..."
    $installScript = "$env:TEMP\dotnet-install.ps1"
    Invoke-WebRequest -Uri 'https://dot.net/v1/dotnet-install.ps1' -OutFile $installScript -UseBasicParsing
    & $installScript -Channel 8.0 -InstallDir 'C:\Program Files\dotnet'

    # Ensure Program Files\dotnet is on the machine PATH
    $machinePath = [Environment]::GetEnvironmentVariable('Path','Machine')
    if ($machinePath -notmatch 'C:\\Program Files\\dotnet') {
      [Environment]::SetEnvironmentVariable('Path', "C:\\Program Files\\dotnet;$machinePath", 'Machine')
    }
  } else {
    Write-Output ".NET 8 or newer already installed"
  }

  # Install Miniconda and Python packages
  # Edit $condaPackages below to include the packages you want installed via conda (or pip after conda)
  $condaInstaller = "$env:TEMP\Miniconda3-latest-Windows-x86_64.exe"
  $installDir = 'C:\Miniconda3'
  $condaPackages = @(
    'numpy',
    'pandas'
  )

  if (-not (Test-Path "$installDir\Scripts\conda.exe")) {
    Write-Output "Downloading Miniconda installer..."
    Invoke-WebRequest -Uri 'https://repo.anaconda.com/miniconda/Miniconda3-latest-Windows-x86_64.exe' -OutFile $condaInstaller -UseBasicParsing
    Write-Output "Installing Miniconda to $installDir (silent)..."
    Start-Process -FilePath $condaInstaller -ArgumentList "/InstallationType=AllUsers /AddToPath=0 /RegisterPython=0 /S /D=$installDir" -Wait -NoNewWindow

    # Add conda to PATH for this session and machine
    $machinePath = [Environment]::GetEnvironmentVariable('Path','Machine')
    $condaPaths = "$installDir\Scripts;$installDir;$installDir\Library\bin"
    if ($machinePath -notmatch [regex]::Escape($installDir)) {
      [Environment]::SetEnvironmentVariable('Path', "$condaPaths;$machinePath", 'Machine')
    }
    $env:Path = "$condaPaths;$env:Path"
  } else {
    Write-Output "Miniconda already installed"
    $env:Path = "C:\Miniconda3\Scripts;C:\Miniconda3;C:\Miniconda3\Library\bin;$env:Path"
  }

  $condaExe = 'C:\Miniconda3\Scripts\conda.exe'
  $pipExe = 'C:\Miniconda3\Scripts\pip.exe'

  if (Test-Path $condaExe) {
    Write-Output "Updating conda..."
    & $condaExe update -n base -y conda | Out-Null

    if ($condaPackages.Count -gt 0) {
      Write-Output "Installing conda packages: $($condaPackages -join ', ')"
      & $condaExe install -n base -y --quiet $($condaPackages -join ' ') | Out-Null
    }

    # Example pip installs (if you have pip-only packages)
    $pipPackages = @()
    if ($pipPackages.Count -gt 0 -and (Test-Path $pipExe)) {
      Write-Output "Installing pip packages: $($pipPackages -join ', ')"
      & $pipExe install --no-warn-script-location $($pipPackages -join ' ') | Out-Null
    }

    & $condaExe clean -a -y | Out-Null
  } else {
    Write-Warning "Conda executable not found; skipping conda package installation"
  }

  # Install Java (required for FragPipe) and FragPipe
  Write-Output "Installing Java for FragPipe"
  choco install temurin17 -y --no-progress | Out-Null

  $fragpipeDir = 'C:\FragPipe'
  if (-not (Test-Path "$fragpipeDir\*.bat")) {
    Write-Output "Downloading and installing FragPipe..."
    New-Item -Path $fragpipeDir -ItemType Directory -Force | Out-Null
    try {
      # Get the latest release download URL
      $releaseApi = "https://api.github.com/repos/Nesvilab/FragPipe/releases/latest"
      Write-Output "Querying FragPipe releases from GitHub API..."
      $release = Invoke-RestMethod -Uri $releaseApi -UseBasicParsing
      $fragpipeAsset = $release.assets | Where-Object { $_.name -like "*jre*.zip" } | Select-Object -First 1

      if ($fragpipeAsset) {
        Write-Output "Found asset: $($fragpipeAsset.name) ($([math]::Round($fragpipeAsset.size/1MB,2)) MB)"
        $fragpipeZip = "$env:TEMP\FragPipe.zip"
        Write-Output "Downloading from $($fragpipeAsset.browser_download_url)..."
        Invoke-WebRequest -Uri $fragpipeAsset.browser_download_url -OutFile $fragpipeZip -UseBasicParsing
        Write-Output "Extracting to $fragpipeDir..."

        # Extract to temp first, then move contents (handles nested directories)
        $tempExtract = "$env:TEMP\FragPipe-Extract"
        if (Test-Path $tempExtract) { Remove-Item $tempExtract -Recurse -Force }
        Expand-Archive -Path $fragpipeZip -DestinationPath $tempExtract -Force

        # Find the actual FragPipe directory (may be nested)
        $extractedItems = Get-ChildItem $tempExtract
        if ($extractedItems.Count -eq 1 -and $extractedItems[0].PSIsContainer) {
          # Single directory - move its contents
          Get-ChildItem $extractedItems[0].FullName | Move-Item -Destination $fragpipeDir -Force
        } else {
          # Multiple items - move all
          Get-ChildItem $tempExtract | Move-Item -Destination $fragpipeDir -Force
        }

        Remove-Item $tempExtract -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item $fragpipeZip -Force -ErrorAction SilentlyContinue
        Write-Output "FragPipe installed to $fragpipeDir"
      } else {
        Write-Warning "No FragPipe JRE release asset found. Available assets:"
        $release.assets | ForEach-Object { Write-Output "  - $($_.name)" }
      }
    } catch {
      Write-Warning "Failed to download/install FragPipe: $_"
    }
  } else {
    Write-Output "FragPipe already installed"
  }

  Write-Output "All packages installed"
} catch {
  Write-Error "Userdata failed: $_"
} finally {
  Stop-Transcript
}
</powershell>
