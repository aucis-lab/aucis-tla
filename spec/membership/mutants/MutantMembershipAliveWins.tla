------------------------- MODULE MutantMembershipAliveWins -------------------------
(* Broken on purpose: for the same incarnation, alive beats suspect and dead,  *)
(* so a stale "alive" keeps overwriting suspicions of a crashed member.        *)
EXTENDS Membership
AliveFirst(status) == CASE status = ALIVE   -> 2
                        [] status = SUSPECT -> 0
                        [] status = DEAD    -> 1
=============================================================================
