# irc-docker

UnrealIRCd 6 and Eggdrop in Docker Compose.

1. Copy `data/unrealircd/conf/unrealircd.conf.example` to `data/unrealircd/conf/unrealircd.conf` and edit it.
2. `docker compose up -d --build`

On first start the container copies UnrealIRCd's stock config files (help, aliases, modules) into
`data/unrealircd/conf/` and generates a self-signed TLS key there. Set `IRC_HOSTNAME` to change the
certificate name. Keys are git-ignored: never commit them.

## License

GPL-2.0-or-later (see `LICENSE`). The config files are based on UnrealIRCd's and Eggdrop's example
configs, which are under the same license.
