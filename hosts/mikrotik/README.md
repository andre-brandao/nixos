# Home router: MikroTik hEX (RB750Gr3)

| Port | Goes to | Network |
|---|---|---|
| ether1 | modem | internet |
| ether2 | Proxmox `eno4` (`vmbr1`) | prod; dev, dmz and home tagged |
| ether3 | Wi-Fi router in AP mode | home |
| ether4 | free, for an IoT access point | iot |
| ether5 | free, for emergencies | management |

| Network | VLAN | Addresses | Can reach |
|---|---|---|---|
| prod | 10 | 10.10.10.x | internet (and bambuddy the printer) |
| dev | 20 | 10.10.20.x | internet |
| dmz | 30 | 10.10.30.x | internet |
| home | 40 | 192.168.40.x | everything, including the router's admin page |
| iot | 50 | 192.168.50.x | internet |

These limits don't apply to Tailscale traffic between machines.

## Change something

| I want to | Edit in `terraform/` |
|---|---|
| reserve an address, add a network, change a port | `network.tf` |
| let one network or machine reach another | `firewall.tf` |

The other files build on those two and rarely change. Then, from the home Wi-Fi:

```sh
cd hosts/mikrotik/terraform && tofu apply
```

Use `tofu`, not `terraform`. The login comes from the root `.env` (`TF_VAR_ros_username`, `TF_VAR_ros_password`).
The state is a local file that git ignores: back it up.

## Move a VM to a network

In its `terraform/main.tf`: `bridge = "vmbr1"`, plus `vlan_id = 20` for dev, `30` for dmz or `40` for home.

## Locked out

1. Move the Proxmox cable from ether2 to ether5 (the servers go offline meanwhile).
2. On Proxmox's own console: `ip addr add 192.168.88.2/24 dev vmbr1`
3. From there, the router is at `192.168.88.1` (user `admin`).

Last resort: reset the router without the default config, run a filled-in copy of `bootstrap.rsc`, save the new
`ca.crt`, remove the old state file, and apply.
