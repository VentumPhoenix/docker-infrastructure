# UrBackup

Central backup server for the Docker hosts and for the Windows computers of family and friends. The server itself is not a stack of this repository: it belongs on a different machine than the data it protects, e.g. as an app on a NAS (TrueNAS: Apps → UrBackup). This folder contains the scripts that connect new devices in one step.

**Upstream:** [uroni/urbackup_backend](https://github.com/uroni/urbackup_backend)

| File | Runs on | What it does |
|---|---|---|
| `new-client.ps1` | your own computer | creates the device on the server, in the right group, and prints the finished install command |
| `install-linux.sh` | the new Linux server | installs the client, connects it, warns about data outside of the backed-up folders |
| `install-windows.ps1` | the new Windows computer | installs the client silently (only with a valid signature) and connects it |

## Add a device

1. On your own computer, in the home network or connected via VPN:

   ```powershell
   $u = 'https://raw.githubusercontent.com/VentumPhoenix/docker-infrastructure/main/urbackup'
   & ([scriptblock]::Create((irm $u/new-client.ps1))) -Url http://<nas>:55414 -Name anna-laptop -Type windows
   ```

   `-Type` is `windows` or `linux`. For Linux, it also asks for the location (`-Location home` or `internet`). The script asks for the password of the UrBackup admin. `-Url` has to be the direct address of the web interface: a script can't pass the login page of Authentik. To leave it out in the future, set the variable `URBACKUP_URL`.
2. Paste the printed command on the new device: on Linux in a terminal, on Windows in PowerShell opened as administrator. It contains the key of this one client, so treat it like a password.
3. After about a minute, the device is online on the status page. The first backup starts on its own: on Windows after a few minutes, on Linux in the next time window at night.

Without `new-client.ps1`: create the client on the status page (Add new client → Internet client/client behind NAT), move it into its group under Settings → Groups, and start the install script. It asks for server, name and key.

To check a device later: `install-linux.sh check` or `install-windows.ps1 -Check`.

## Setup of the server

The devices get all settings from their group, so nothing has to be configured on them. `new-client.ps1` expects these two groups (Settings → Groups):

| Setting | `Windows Clients` | `Linux Server` |
|---|---|---|
| Incremental file backup | every 5 hours | every 20 hours, window `1-7/02-06` |
| Folders | `C:\Users` | see below |
| Image backup | `C`, every 7 days (full: 60 days) | off |
| Internet mode | on, encrypted and compressed, no speed limit | same |
| Always connect via Internet mode | off, so the local network is used at home | same |
| Allow clients to start file restores | yes | no |
| All other client permissions | no | no |

- **Interval of 20 hours, not 24:** a backup starts 24 hours after the last one, so it drifts a few minutes later every night, until it misses the window and a day is skipped.
- **Folders on Linux:** the flags leave out `follow_symlinks`. With this default flag, a single link such as `/etc/rmt` → `/usr/sbin/rmt` can pull the whole system into the backup. `/srv` and `/usr/local` are optional, so a missing folder is no error.

  ```
  /etc|etc/symlinks_optional,share_hashes;/home|home/symlinks_optional,share_hashes;/root|root/symlinks_optional,share_hashes;/opt|opt/symlinks_optional,share_hashes;/var|var/symlinks_optional,share_hashes;/srv|srv/optional,symlinks_optional,share_hashes;/usr/local|usr_local/optional,symlinks_optional,share_hashes
  ```

- **Excluded files on Linux:** `*.tmp;*~;*.bak;/mnt/*;/tmp/*;/proc/*;/dev/*;/run/*;/lost+found/*;/var/tmp/*;/var/lib/docker/overlay2/*;/var/lib/docker/containers/*`
- **Storage limit:** set Settings → General → Server → "Global soft filesystem quota", e.g. to `90%`. If it is empty, the nightly cleanup keeps only the *minimum* number of backups, no matter how much space is free.
- **Port 55415** has to be reachable from the Internet for devices outside of the home network. Port 55414 (web interface) stays behind the reverse proxy with Authentik.

## Updates

The server downloads new client versions and installs them silently on all connected devices. That needs three settings, all on by default: "Download client from update server" and "Autoupdate clients" (Settings → General → Server) and "Perform autoupdates silently" (Settings → General → Client). The scripts are therefore only needed once per device. The server is updated like every other app on its host.

## Notes

- **Fast at home:** the server finds devices in the local network by broadcast. In a container with its own network, broadcasts don't get through, so the app has to use the host network (TrueNAS: Edit app → Host Network). Until then, devices at home also connect through the public address.
- **Local ports:** the Linux client listens on ports 35621 and 35623 so the server can reach it at home (`--lan`). Everywhere else, `--internet-only` switches that off (`INTERNET_ONLY=true` in `/etc/default/urbackupclient`). `new-client.ps1` adds the right option. Without one, `install-linux.sh` closes the ports if the IP looks public.
- **Restoring files:** the tray icon has the entry "Access/restore backups". It opens the web interface and shows only the files of the signed-in Windows user. If Authentik is in front of the web interface, every person needs an account there.
- **Databases** are copied while they run, which is not reliably consistent. See CONVENTIONS § 11.
- **Signature:** `install-windows.ps1` stops unless the installer is signed by Infscape UG, the company behind UrBackup. Upstream publishes no such signature for the Linux installer, so the script only accepts HTTPS downloads from the addresses of the project.
