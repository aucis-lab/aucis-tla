----------------------------- MODULE MCCASPaxosRetry -----------------------------
(* Model for checking CASPaxos with a retry: the first director may run two   *)
(* rounds, one below and one above the only round of the second. The third    *)
(* is only an acceptor.                                                       *)
EXTENDS MCCASPaxos
MaxRounds == <<2, 1, 0>>
RoundLimit == \A director \in Directors :
                  counter[director] <= MaxRounds[DirectorIndex[director]]
=============================================================================
