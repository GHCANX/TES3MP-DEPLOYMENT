# Where to host

TES3MP's server is light: 1 vCPU and 1 GB of RAM handle a small group. It needs an **x86_64** machine, because upstream publishes no ARM builds.

## A VPS (recommended)

Any provider with a Debian, Ubuntu, Fedora, Rocky/Alma or Arch image works. Pick the region closest to your players. Common choices:

- **Hetzner Cloud**: cheapest per GB in Europe and the US. Pick an x86 (Intel/AMD) plan, not the Arm (CAX) ones.
- **DigitalOcean**, **Linode (Akamai)**, **Vultr**: smallest shared-CPU plan is enough.
- **Oracle Cloud free tier**: free, but choose the AMD "VM.Standard.E2.1.Micro" shape. The free Ampere shapes are ARM and won't run TES3MP.

Steps on any of them:

1. Create a server with Ubuntu 24.04 or Debian 12/13 and add your SSH key.
2. In the provider's own firewall (often called a security group or cloud firewall), allow **UDP 25565** inbound, and keep SSH (TCP 22) open.
3. SSH in and run the installer from the README.

### Hands-off setup with cloud-init

Most providers accept "user data" when you create a server. Paste this to have the server install itself on first boot:

```yaml
#cloud-config
runcmd:
  - curl -fsSL https://raw.githubusercontent.com/GHCANX/TES3MP-DEPLOYMENT/main/install.sh | bash -s -- --yes --name "My Morrowind server"
```

## Docker hosts

Anything that runs Docker works with the compose file: a NAS, a home server, or a VPS you already use for other things. See [docker.md](docker.md).

## Hosting from home

1. Run the installer or the Docker image on an always-on x86_64 machine.
2. On your router, forward **UDP 25565** to that machine's local IP.
3. Give players your public IP. If it changes, a free dynamic DNS service gives you a stable name.

Some internet providers use CGNAT, which blocks incoming connections. If port forwarding doesn't work, a VPS is the simple fix.
