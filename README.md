# Aucis TLA+

TLA+ specifications of the [Aucis](https://github.com/aucis-lab/aucis) protocols.

- [Concepts](docs/concepts.md): the shared vocabulary and rules the specifications use.
- `spec/`: the specifications. Each model `MC<Name>` is checked with `spec/MC<Name>.cfg` and must pass.
  Each `Bug<Name>` is broken on purpose and must be caught, which shows the checks can find that mistake.

## Development

Run `nix develop` for a shell with TLC and `just`.

- `just`: list the recipes
- `just check`: check every model, then every broken version
- `just model <MCName>`: check one model

A passing check covers only the bounds in its configuration. It is evidence, not a proof.

## License

Apache-2.0. See [LICENSE](LICENSE).
