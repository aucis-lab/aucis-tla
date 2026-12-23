------------------------------- MODULE MCCASPaxos -------------------------------
(* Model for checking CASPaxos: each director runs at most one round.         *)
(* Only safety is checked, so symmetry over the changes is sound. Directors   *)
(* are not symmetric: their order breaks ties between ballots.                *)
EXTENDS CASPaxos, TLC
ChangeSymmetry == Permutations(Changes)
=============================================================================
