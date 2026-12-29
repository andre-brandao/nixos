# First config after a reset without defaults: only what Terraform needs to
# connect. Replace both CHANGE_ME in a copy outside the repo.
:delay 15s
# no firewall yet: internet port stays off until Terraform has run
/interface ethernet set [find default-name=ether1] disabled=yes
/ip address add address=192.168.88.1/24 interface=ether5
# discovery and MAC login only on the management port, never towards the internet
/interface list add name=MGMT
/interface list member add list=MGMT interface=ether5
/ip neighbor discovery-settings set discover-interface-list=MGMT
/tool mac-server set allowed-interface-list=MGMT
/tool mac-server mac-winbox set allowed-interface-list=MGMT
/system clock set time-zone-name=America/Sao_Paulo
/user add name=terraform group=full password="CHANGE_ME"
/user set admin password="CHANGE_ME_TOO"
# 127.0.0.1: Terraform connects through an SSH tunnel
/certificate add name=ca common-name=ros-ca key-usage=key-cert-sign,crl-sign days-valid=3650
/certificate sign ca
:delay 10s
/certificate add name=web common-name=192.168.88.1 subject-alt-name=IP:192.168.88.1,IP:127.0.0.1 key-usage=digital-signature,key-encipherment,tls-server days-valid=3650
/certificate sign web ca=ca
:delay 10s
/certificate export-certificate ca
/ip service set www-ssl certificate=web disabled=no
/ip service disable telnet,ftp,www,api,api-ssl
