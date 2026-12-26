# SOPS Secret Architecture Roadmap

This roadmap tracks the planned move from a single shared `age` key to per-host secret isolation and hardware-backed recovery.

## Current State

- `.sops.yaml` defines one `age` recipient (`&gaurav`) for `(secrets|hosts)/.*\.yaml$`.
- All secrets live in `secrets/secrets.yaml`.
- `atlas`, `titan`, and `coffee` import `./secrets/default.nix`; `hades` does not yet have a host `secrets/` module.
- `home/sops.nix` decrypts using `~/.config/sops/age/keys.txt`.

---

## Phase 1: Host-Specific Keys

**Goal:** Ensure that compromising one machine (for example, a laptop) does not expose secrets intended only for other machines (for example, a server).

### 1. Gather per-host public keys

- **NixOS hosts (`atlas`, `titan`, `hades`)**: derive `age` public keys from existing SSH host keys:
  ```bash
  nix shell nixpkgs#ssh-to-age -c sh -c 'ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub'
  ```
  (Using these at activation time also requires configuring `sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];` for those hosts, or storing the converted key in `~/.config/sops/age/keys.txt`.)
- **macOS (`coffee`)**: use a dedicated `age` key at `~/.config/sops/age/keys.txt`:
  ```bash
  age-keygen -y ~/.config/sops/age/keys.txt
  ```

### 2. Update `.sops.yaml`

Replace the single rule with per-host and shared rules:

```yaml
keys:
  - &gaurav age1... # Master user key (can decrypt everything)
  - &atlas age1...
  - &titan age1...
  - &hades age1...
  - &coffee age1...

creation_rules:
  # Host-specific secrets
  - path_regex: ^hosts/atlas/.*\.yaml$
    key_groups:
      - age:
          - *gaurav
          - *atlas

  - path_regex: ^hosts/titan/.*\.yaml$
    key_groups:
      - age:
          - *gaurav
          - *titan

  - path_regex: ^hosts/hades/.*\.yaml$
    key_groups:
      - age:
          - *gaurav
          - *hades

  - path_regex: ^hosts/coffee/.*\.yaml$
    key_groups:
      - age:
          - *gaurav
          - *coffee

  # Shared secrets (all hosts)
  - path_regex: ^secrets/.*\.yaml$
    key_groups:
      - age:
          - *gaurav
          - *atlas
          - *titan
          - *hades
          - *coffee
```

---

## Phase 2: Split Secrets to Reduce Blast Radius

**Goal:** Keep `secrets/secrets.yaml` limited to secrets genuinely shared across machines.

- **Shared (`secrets/secrets.yaml`)**: `signing-key`, `signing-pub-key`, `allowed-signers`, `github-key`, `npm_auth_token`, shared `sshconfig`.
- **Host-specific**:
  - `hosts/coffee/secrets.yaml`: move `indiefluence-vps` and `indiefluence-vps-pub` (used only by `hosts/coffee/secrets/default.nix`).
  - `hosts/atlas/secrets.yaml` / `hosts/titan/secrets.yaml`: consider scoping desktop-only tokens such as `nix_access_tokens` (used for the Vicinae Nix extension template) if needed.
  - `hosts/hades/secrets.yaml`: add once `hades` starts consuming SOPS secrets.

Update `sopsFile` on moved secrets (or override `sops.defaultSopsFile` per host) to point to the host-specific YAML file.

---

## Phase 3: Hardware-Backed Master Key

**Goal:** Move the `&gaurav` master key onto a hardware token (for example, a YubiKey via `age-plugin-yubikey`) so master decryption requires physical presence and a PIN.

---

## Checklist

- [ ] Collect public `age` keys for `atlas`, `titan`, `hades`, and `coffee`.
- [ ] Update `.sops.yaml` with host anchors and per-host `creation_rules`.
- [ ] Create `hosts/coffee/secrets.yaml` and move `indiefluence-vps` / `indiefluence-vps-pub`.
- [ ] Scope desktop/server-only secrets as needed (and decide whether `hades` needs a `secrets/` module).
- [ ] Re-encrypt all affected files with `sops updatekeys <file>` (and `sops rotate -i <file>` if retiring any old key).
- [ ] Evaluate `age-plugin-yubikey` for the master `&gaurav` key.
