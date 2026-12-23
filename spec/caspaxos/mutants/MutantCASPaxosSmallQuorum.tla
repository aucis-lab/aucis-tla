---------------------------- MODULE MutantCASPaxosSmallQuorum ----------------------------
(* Broken on purpose: any acceptors form a quorum, even one alone, so two     *)
(* quorums need not intersect and a round can miss the chosen value.          *)
EXTENDS CASPaxos
AnyAcceptors == SUBSET Directors \ {{}}
=============================================================================
