---------------------------- MODULE MutantCASPaxosForgetCounter ----------------------------
(* Broken on purpose: a director's counter is not on disk, so after a         *)
(* restart it uses a ballot again, for a different value.                     *)
EXTENDS CASPaxos
Restart(director) ==
    /\ counter' = [counter EXCEPT ![director] = 0]
    /\ round' = [round EXCEPT ![director] = NoRound]
    /\ UNCHANGED <<messages, promised, accepted, submitted, replies,
                   repliedBefore, votes>>
SpecWithRestart ==
    Init /\ [][Next \/ \E director \in Directors : Restart(director)]_vars
=============================================================================
