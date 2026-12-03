<#
.SYNOPSIS
    Configures development environment configuring ssh, git and other tools.

.DESCRIPTION
    Prompts for an email address and Git username at runtime, generates Ed25519 SSH keys
    for GitHub authentication and Git commit signing, and applies global Git configuration
    settings including SSH-based commit and tag signing.

.EXAMPLE
    .\DevSetup.ps1
    Runs the setup script interactively and prompts for your email address and Git username.

.NOTES
    Prerequisites:
    - OpenSSH (ssh-keygen) and Git must be installed and available in PATH.

    Author: HardcodeCoder
    Created: 03 December 2026
    Last Modified: 03 December 2026
    Version: 1.0.0
    Required Modules: PowerShell Remoting
#>


# Source helper scripts
. (Join-Path -Path $PSScriptRoot -ChildPath "..\Utils.ps1")


Write-CenteredText '======================================================================'
Write-CenteredText 'Development Environment Setup Script'
Write-CenteredText '======================================================================'


$GitUserName = Read-Host -Prompt 'Enter your Git username: '
$GitEmail = Read-Host -Prompt 'Enter your Git email: '
$SSHBaseDirectory = Join-Path -Path $HOME -ChildPath '.ssh'


# SSH Keys generation for authenticating with github
Write-TaskHeader 'Configuring ssh key for Github authentication'
$SSHAuthenticationDirectory = Join-Path -Path $SSHBaseDirectory -ChildPath 'authentication'
$GitHubAuthenticationKeyPath = Join-Path -Path $SSHAuthenticationDirectory -ChildPath 'github_ed25519'

Write-Host "Creating directory to store authentication keys: $SSHAuthenticationDirectory"
New-Item -Path $SSHAuthenticationDirectory -ItemType Directory -Force | Out-Null

Write-Host 'Generating SSH key using Ed25519 algorithm'
ssh-keygen -t ed25519 -C "$GitEmail" -f "$GitHubAuthenticationKeyPath"

Write-Host 'Adding key to SSH agent'
ssh-add "$GitHubAuthenticationKeyPath"
Write-Host ""


# SSH Keys generation for signing git commits
Write-TaskHeader 'Configuring SSH key for signing Git commits'
$SSHSigningDirectory = Join-Path -Path $SSHBaseDirectory -ChildPath 'signing'
$GitSigningKeyPath = Join-Path -Path $SSHSigningDirectory -ChildPath 'git_ed25519'

Write-Host "Creating directory to store signing keys: $SSHSigningDirectory"
New-Item -Path $SSHSigningDirectory -ItemType Directory -Force | Out-Null

Write-Host 'Generating SSH key using Ed25519 algorithm'
ssh-keygen -t ed25519 -C "$GitEmail" -f "$GitSigningKeyPath"

Write-Host 'Adding key to SSH agent'
ssh-add "$GitSigningKeyPath"
Write-Host ""


# Configuring global configs for git
$GitSigningPublicKeyPath = "${GitSigningKeyPath}.pub"

Write-Host 'Configuring Git username and email'
git config --global user.name "$GitUserName"
git config --global user.email "$GitEmail"

Write-Host 'Configuring commit signing key'
git config --global gpg.format ssh
git config --global user.signingkey "$GitSigningPublicKeyPath"
git config --global commit.gpgsign true
git config --global tag.gpgSign true
Write-Host ""