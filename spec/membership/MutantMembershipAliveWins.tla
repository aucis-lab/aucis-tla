---------------------------- MODULE MutantMembershipAliveWins ----------------------------
(* Broken on purpose: for the same incarnation, alive beats suspect and dead,  *)
(* so a stale "alive" keeps overwriting suspicions of a crashed member.        *)
EXTENDS Membership
AliveFirst(st) == CASE st = ALIVE   -> 2
                    [] st = SUSPECT -> 0
                    [] st = DEAD    -> 1
=============================================================================
