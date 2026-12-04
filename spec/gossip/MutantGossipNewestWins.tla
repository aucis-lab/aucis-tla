---------------------------- MODULE MutantGossipNewestWins ----------------------------
(* Broken on purpose: the entry received last wins, whatever its incarnation. *)
EXTENDS Gossip
NewestWins(a, b) == b
=============================================================================
