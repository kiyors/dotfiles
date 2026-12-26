# Secrets & SOPS (`age`)

This repository encrypts sensitive files with [`sops`](https://github.com/getsops/sops) and [`age`](https://github.com/FiloSottile/age), decrypted at activation time by [`sops-nix`](https://github.com/Mic92/sops-nix).

---

## 1. Current Architecture

- **Shared module** (`home/sops.nix`):
  - Uses `myLib.mkHomeModule` with `name = "secrets.sops"` and `enableDefault = true`.
  - Sets `sops.age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt"`.
  - Points `sops.defaultSopsFile` at `secrets/secrets.yaml`.
  - Installs `sops` and `age` into the user's Home Manager profile.
- **Encryption policy** (`.sops.yaml`):
  - Currently defines a single `age` recipient (`&gaurav`) matching `(secrets|hosts)/.*\.yaml$`.
  - Per-host key isolation is planned — see [SOPS Roadmap](sops-roadmap.md).
- **Per-host wiring**:
  - `hosts/atlas/secrets/default.nix` and `hosts/titan/secrets/default.nix`: decrypt `sshconfig`, `github-key` (`0600`), `signing-key` (`0600`), `signing-pub-key`, `allowed-signers`, `nix_access_tokens`, and `npm_auth_token`; render `.npmrc` and `~/.config/vicinae/secrets.json` via `sops.templates`.
  - `hosts/coffee/secrets/default.nix`: decrypts `sshconfig`, `github-key` (`0600`), `signing-key` (`0600`), `signing-pub-key`, `allowed-signers`, `indiefluence-vps` (`0600`), `indiefluence-vps-pub`, and `npm_auth_token`; renders `.npmrc` via `sops.templates`.
  - `hosts/hades/` does not currently import a host `secrets/` module.
- **SSH config integration**: `sshconfig` is decrypted to the default `sops-nix` path and included from `~/.ssh/config` via `programs.ssh.includes` (with `home/ssh.nix` owning the base config).

---

## 2. Generate or Prepare an `age` Key

Because `home/sops.nix` explicitly sets `sops.age.keyFile` to `~/.config/sops/age/keys.txt`, `sops-nix` expects an `age` private key file at that path.

### Option A: Generate a dedicated `age` key (Recommended)

```bash
# Install age temporarily if not already on PATH
nix profile install nixpkgs#age

mkdir -p ~/.config/sops/age
chmod 700 ~/.config/sops/age
age-keygen -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt
```

Never commit `~/.config/sops/age/keys.txt`.

Print the corresponding **public key** (for `.sops.yaml`):

```bash
age-keygen -y ~/.config/sops/age/keys.txt
```

### Option B: Derive from an existing SSH key

If you prefer managing an `ed25519` SSH keypair instead, you can convert it to an `age` key using `ssh-to-age`:

```bash
# Public key (for .sops.yaml)
nix shell nixpkgs#ssh-to-age -c sh -c 'ssh-to-age < ~/.ssh/id_ed25519.pub'

# Private key (store at ~/.config/sops/age/keys.txt)
mkdir -p ~/.config/sops/age && chmod 700 ~/.config/sops/age
nix shell nixpkgs#ssh-to-age -c sh -c 'ssh-to-age -private-key -i ~/.ssh/id_ed25519 > ~/.config/sops/age/keys.txt'
chmod 600 ~/.config/sops/age/keys.txt
```

> Using an SSH key directly without converting it requires also setting `sops.age.sshKeyPaths` in `home/sops.nix`.

---

## 3. Forking or Using Your Own Secrets

1. **Update `.sops.yaml`**: replace the `&gaurav` public key with your own `age1...` public key.
2. **Edit or recreate `secrets/secrets.yaml`**:
   ```bash
   sops secrets/secrets.yaml
   ```
   Ensure the keys match what your host's `secrets/default.nix` expects (`sshconfig`, `github-key`, `signing-key`, `signing-pub-key`, `allowed-signers`, `npm_auth_token`, plus `nix_access_tokens` on NixOS desktops or `indiefluence-vps*` on `coffee`).
3. **Rebuild** so `sops-nix` decrypts and writes the files and templates.

---

## 4. Day-to-Day Secret Management

### Edit secrets

```bash
sops secrets/secrets.yaml
```

### Add a recipient

Add the new public key to `.sops.yaml`, then re-encrypt the data key metadata for the updated recipient list:

```bash
sops updatekeys secrets/secrets.yaml
```

### Remove a recipient (rotate keys)

After removing a recipient from `.sops.yaml` (especially if a key may be compromised), rotate the data encryption key so the removed key can no longer decrypt the file:

```bash
sops rotate -i secrets/secrets.yaml
```

---

## 5. Local Key Storage & Permissions

- **Standard path on all platforms**: `~/.config/sops/age/keys.txt` (enforced by `home/sops.nix`, overriding macOS's default `~/Library/Application Support/sops/age/keys.txt`).
- **Required permissions**:

```bash
chmod 700 ~/.config/sops/age
chmod 600 ~/.config/sops/age/keys.txt
```

---

## 6. Planned Improvements

Host-specific keys, splitting `secrets/secrets.yaml` by host to reduce blast radius, and hardware-backed master keys are tracked in [SOPS Roadmap](sops-roadmap.md).
