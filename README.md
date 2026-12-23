# Aucis TLA+

TLA+ specifications of the [Aucis](https://github.com/aucis-lab/aucis) protocols.

- [Concepts](docs/concepts.md): the shared vocabulary and rules the specifications use.
- `spec/<name>/`: one folder per specification, for example `spec/membership/`. In each folder:
  - `<Name>.tla`: the specification, with its design written as comments.
  - `MC<Name>.tla` and `.cfg`: a model with bounds. It must pass.
  - `mutants/Mutant<Name><Mistake>.tla` and `.cfg`: the specification broken on purpose. It must be caught, which shows the checks can find that mistake.

## Specifications

- [Membership](spec/membership/Membership.tla): which directors are alive, kept by gossip. A hint only.
- [CASPaxos](spec/caspaxos/CASPaxos.tla): the director cluster's state store, a linearizable register per key.

## Development

Run `nix develop` for a shell with TLC and `just`.

- `just`: list the recipes
- `just check`: check every model, then every mutant
- `just model <dir> <name>`: check one model, for example `just model membership MCMembership`
- `just mutant <dir> <name>`: check one mutant, for example `just mutant membership MutantMembershipHub`

A passing check covers only the bounds in its configuration. It is evidence, not a proof.

## License

Apache-2.0. See [LICENSE](LICENSE).
