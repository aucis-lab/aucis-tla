------------------------- MODULE MutantMembershipNewestWins -------------------------
(* Broken on purpose: the entry received last wins, whatever its incarnation. *)
EXTENDS Membership
NewestWins(local, received) == received
=============================================================================
