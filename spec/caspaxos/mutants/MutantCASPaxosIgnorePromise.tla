---------------------------- MODULE MutantCASPaxosIgnorePromise ----------------------------
(* Broken on purpose: an acceptor accepts even after promising a higher       *)
(* ballot, so an old round can still get a value chosen behind a newer one.   *)
EXTENDS CASPaxos
AcceptAnyway(acceptor, message) ==
    /\ message \in messages
    /\ message.type = "accept"
    /\ LET vote == [ballot |-> message.ballot, value |-> message.value]
       IN /\ promised' = [promised EXCEPT ![acceptor] =
                             IF Below(@, message.ballot) THEN message.ballot ELSE @]
          /\ accepted' = [accepted EXCEPT ![acceptor] = vote]
          /\ votes' = [votes EXCEPT ![acceptor] = @ \cup {vote}]
    /\ Send([type |-> "accepted", from |-> acceptor,
             ballot |-> message.ballot, value |-> message.value])
    /\ UNCHANGED <<counter, round, submitted, replies, repliedBefore>>
=============================================================================
