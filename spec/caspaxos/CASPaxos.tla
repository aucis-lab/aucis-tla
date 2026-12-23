-------------------------------- MODULE CASPaxos ---------------------------------
(***************************************************************************)
(* The state store of the Aucis director cluster, kept by CASPaxos.        *)
(*                                                                         *)
(* SYSTEM MODEL                                                            *)
(*                                                                         *)
(* A set Directors of n servers. Each runs a director, which is a          *)
(* proposer, and a CASPaxos node, which is an acceptor.                    *)
(* These are the roles of CASPaxos, not the participants of a group.       *)
(*                                                                         *)
(* A server may crash and restart at any time. What it must not forget is  *)
(* on disk: its acceptor's promise and accepted value, and the highest     *)
(* counter its director used. So a restarted server is the same process,   *)
(* which was slow for a while and lost the round it was running, and a     *)
(* crash for good is a process that takes no more steps. Neither needs an  *)
(* action of its own. This differs from spec/membership, where a restarted *)
(* member is a new process: there nothing is on disk.                      *)
(*                                                                         *)
(* Safety holds for any number of crashes. Progress needs a majority of    *)
(* correct servers: CAMP_{n,t}[t < n/2].                                   *)
(*                                                                         *)
(* Channels are fair-lossy. Every message ever sent stays in the set       *)
(* messages and may be received at any time, any number of times, or       *)
(* never. That covers loss, delay, duplication and reordering at once.     *)
(*                                                                         *)
(* Only safety is checked. Liveness needs a single active proposer for     *)
(* long enough, which Aucis gets from the gossip hint (spec/membership).   *)
(* Safety must not depend on it.                                           *)
(*                                                                         *)
(* ABSTRACTION                                                             *)
(*                                                                         *)
(* A linearizable register per key. A client changes it with change(f):    *)
(* the register goes from v to f(v), and the client gets f(v) back. A read *)
(* is change(identity). Keys are independent: group records and the        *)
(* group-id counter are each one key. This spec models one key.            *)
(*                                                                         *)
(*   client -- change(f) --> director   -- prepare/accept ---> acceptors   *)
(*          <-- f(v) ------- (proposer) <- promise/accepted -- (p1..pn)    *)
(*                                                                         *)
(* The value is modelled as the sequence of changes applied to it, so      *)
(* f_c(v) appends change c. A change in Aucis is a compare-and-set on the  *)
(* record's version (its term), so applying the same change twice is a     *)
(* no-op: f_c appends c only if c is not already there.                    *)
(*                                                                         *)
(* ALGORITHM                                                               *)
(*                                                                         *)
(* A ballot is <<counter, director>>, ordered by counter, then by          *)
(* director. Each director keeps the highest counter it has used on disk,  *)
(* so it never uses the same ballot twice, not even after a restart.       *)
(* One ballot, one director, one value.                                    *)
(*                                                                         *)
(*      <<1, p1>> < <<1, p2>> < <<2, p1>> < <<2, p2>> < ...                *)
(*      \___ same counter __/   higher counter wins                        *)
(*                                                                         *)
(* One round of change(f_c) by director p with ballot b:                   *)
(*                                                                         *)
(*      p                          acceptors (a majority Q)                *)
(*      |--- prepare(b) --------->|  promise b if b > promised             *)
(*      |<-- promise(b, vote) ----|  vote: last accepted ballot and value  *)
(*      |  v := f_c(value of the highest vote in Q)                        *)
(*      |--- accept(b, v) ------->|  accept if b >= promised               *)
(*      |<-- accepted(b, v) ------|                                        *)
(*      |  a majority accepted: v is chosen, reply v to the client         *)
(*                                                                         *)
(*   - Submit: a client submits a change.                                  *)
(*   - Prepare: a director starts a round with a new ballot. It may do so  *)
(*     at any time, also to give up its current round: a timeout.          *)
(*   - Promise: an acceptor promises a ballot higher than any it promised. *)
(*   - Propose: with promises from a majority, the director applies f_c    *)
(*     to the value with the highest accepted ballot and asks to accept it.*)
(*   - Accept: an acceptor accepts unless it promised a higher ballot.     *)
(*   - Reply: with accepts from a majority, the value is chosen and the    *)
(*     director replies to the client.                                     *)
(*                                                                         *)
(* For example, p1 wants c2 and p2 wants c1:                               *)
(*                                                                         *)
(*      <<1, p1>>  p1 prepares, but p2 takes over: its accept is rejected  *)
(*      <<1, p2>>  p2 reads <<>>, and <<c1>> is chosen                     *)
(*      <<2, p1>>  p1 retries, reads <<c1>>, and <<c1, c2>> is chosen      *)
(*                                               ^ extends, never replaces *)
(*                                                                         *)
(* A round that gives up has an unknown outcome: its value may still be    *)
(* chosen later, when another round reads it. The retry then applies the   *)
(* same change again, which is why f_c must be safe to apply twice.        *)
(*                                                                         *)
(* Out of scope: the one-round-trip optimisation (a director reuses its    *)
(* last accepted value and skips prepare), deleting keys, and changing the *)
(* set of acceptors, so also replacing a server that lost its disk.        *)
(* Rejections and the gossip ballot hint only help a director pick a high  *)
(* enough counter sooner, so they are left out.                            *)
(*                                                                         *)
(* PROPERTIES                                                              *)
(*                                                                         *)
(* A value is chosen at ballot b when a majority accepted it at b.         *)
(*                                                                         *)
(* Safety:                                                                 *)
(*   - OneValuePerBallot: all accepts at one ballot carry the same value.  *)
(*   - ChosenExtended: once a value is chosen, every value accepted at a   *)
(*     higher ballot extends it. So chosen values only move forward        *)
(*     through the changes and never fork.                                 *)
(*   - RepliedChosen: a director replies only with a chosen value.         *)
(*   - Linearizable: a reply to change c contains c, and extends every     *)
(*     reply that came before c was submitted.                             *)
(*   - ExactlyOnce: no chosen value applies a change twice. It rests on    *)
(*     f_c skipping a change it has already applied.                       *)
(*   - NoFabrication: values contain only submitted changes.               *)
(***************************************************************************)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS Directors,   \* director ids, each also an acceptor
          Changes,     \* change ids, each submitted at most once
          MaxCounter   \* highest ballot counter, a model bound

-----------------------------------------------------------------------------
(* Ballots and quorums *)

\* A fixed order on directors, used only to break ties between ballots.
DirectorIndex ==
    CHOOSE index \in [Directors -> 1..Cardinality(Directors)] :
        \A first, second \in Directors :
            index[first] = index[second] => first = second

\* <<counter, director index>>; <<0, 0>> is below every real ballot.
Ballot == (0..MaxCounter) \X (0..Cardinality(Directors))
NoBallot == <<0, 0>>

Below(lower, higher) ==
    \/ lower[1] < higher[1]
    \/ /\ lower[1] = higher[1]
       /\ lower[2] < higher[2]

AtMost(lower, higher) == lower = higher \/ Below(lower, higher)

Quorums == {quorum \in SUBSET Directors :
                2 * Cardinality(quorum) > Cardinality(Directors)}

-----------------------------------------------------------------------------
(* Values *)

\* A value is the sequence of changes applied to the register, at most
\* once each, so its length is bounded by the number of changes.
Value == UNION {[1..length -> Changes] : length \in 0..Cardinality(Changes)}

Contains(value, change) ==
    \E position \in 1..Len(value) : value[position] = change

\* f_c: a compare-and-set, so applying it twice changes nothing.
Apply(change, value) ==
    IF Contains(value, change) THEN value ELSE Append(value, change)

IsPrefix(prefix, value) ==
    /\ Len(prefix) <= Len(value)
    /\ SubSeq(value, 1, Len(prefix)) = prefix

NoDuplicates(value) ==
    \A first, second \in 1..Len(value) :
        value[first] = value[second] => first = second

-----------------------------------------------------------------------------
(* Messages and rounds *)

Vote == [ballot: Ballot, value: Value]
NoVote == [ballot |-> NoBallot, value |-> <<>>]

Message ==
         [type: {"prepare"}, ballot: Ballot]
    \cup [type: {"promise"}, from: Directors, ballot: Ballot, vote: Vote]
    \cup [type: {"accept"}, ballot: Ballot, value: Value]
    \cup [type: {"accepted"}, from: Directors, ballot: Ballot, value: Value]

IDLE    == "idle"
PREPARE == "prepare"
ACCEPT  == "accept"

Round == [phase: {IDLE, PREPARE, ACCEPT}, change: Changes \cup {"none"},
          ballot: Ballot, value: Value]
NoRound == [phase |-> IDLE, change |-> "none", ballot |-> NoBallot, value |-> <<>>]

VARIABLES messages,       \* every message ever sent
          promised,       \* promised[acceptor]: highest ballot it promised (on disk)
          accepted,       \* accepted[acceptor]: its last accepted vote (on disk)
          counter,        \* counter[director]: highest counter it used (on disk)
          round,          \* round[director]: the round it is running
          submitted,      \* changes submitted by clients
          replies,        \* replies[change]: values replied for it
          repliedBefore,  \* repliedBefore[change]: values replied before it was submitted
          votes           \* votes[acceptor]: every vote it ever cast, for the properties

vars == <<messages, promised, accepted, counter, round, submitted, replies,
          repliedBefore, votes>>

AllReplies == UNION {replies[change] : change \in Changes}

TypeOK == /\ messages \subseteq Message
          /\ promised \in [Directors -> Ballot]
          /\ accepted \in [Directors -> Vote]
          /\ counter \in [Directors -> 0..MaxCounter]
          /\ round \in [Directors -> Round]
          /\ submitted \subseteq Changes
          /\ replies \in [Changes -> SUBSET Value]
          /\ repliedBefore \in [Changes -> SUBSET Value]
          /\ votes \in [Directors -> SUBSET Vote]

Init == /\ messages = {}
        /\ promised = [acceptor \in Directors |-> NoBallot]
        /\ accepted = [acceptor \in Directors |-> NoVote]
        /\ counter = [director \in Directors |-> 0]
        /\ round = [director \in Directors |-> NoRound]
        /\ submitted = {}
        /\ replies = [change \in Changes |-> {}]
        /\ repliedBefore = [change \in Changes |-> {}]
        /\ votes = [acceptor \in Directors |-> {}]

-----------------------------------------------------------------------------
(* Actions *)

Send(message) == messages' = messages \cup {message}

Submit(change) ==
    /\ change \notin submitted
    /\ submitted' = submitted \cup {change}
    /\ repliedBefore' = [repliedBefore EXCEPT ![change] = AllReplies]
    /\ UNCHANGED <<messages, promised, accepted, counter, round, replies, votes>>

\* Start a round for a change, or give up the current round and start another.
Prepare(director, change) ==
    LET ballot == <<counter[director] + 1, DirectorIndex[director]>>
    IN /\ change \in submitted
       /\ replies[change] = {}
       /\ counter[director] < MaxCounter
       /\ counter' = [counter EXCEPT ![director] = @ + 1]
       /\ round' = [round EXCEPT ![director] =
                      [phase |-> PREPARE, change |-> change,
                       ballot |-> ballot, value |-> <<>>]]
       /\ Send([type |-> "prepare", ballot |-> ballot])
       /\ UNCHANGED <<promised, accepted, submitted, replies, repliedBefore, votes>>

Promise(acceptor, message) ==
    /\ message \in messages
    /\ message.type = "prepare"
    /\ Below(promised[acceptor], message.ballot)
    /\ promised' = [promised EXCEPT ![acceptor] = message.ballot]
    /\ Send([type |-> "promise", from |-> acceptor,
             ballot |-> message.ballot, vote |-> accepted[acceptor]])
    /\ UNCHANGED <<accepted, counter, round, submitted, replies, repliedBefore, votes>>

\* The vote with the highest ballot among a set of promises.
HighestVote(promises) ==
    LET highest == CHOOSE promise \in promises :
                       \A other \in promises :
                           AtMost(other.vote.ballot, promise.vote.ballot)
    IN highest.vote

Propose(director) ==
    LET current == round[director]
    IN /\ current.phase = PREPARE
       /\ \E quorum \in Quorums :
            LET promises == {message \in messages : /\ message.type = "promise"
                                                    /\ message.ballot = current.ballot
                                                    /\ message.from \in quorum}
                value == Apply(current.change, HighestVote(promises).value)
            IN /\ {promise.from : promise \in promises} = quorum
               /\ round' = [round EXCEPT ![director].phase = ACCEPT,
                                         ![director].value = value]
               /\ Send([type |-> "accept", ballot |-> current.ballot, value |-> value])
       /\ UNCHANGED <<promised, accepted, counter, submitted, replies,
                      repliedBefore, votes>>

Accept(acceptor, message) ==
    /\ message \in messages
    /\ message.type = "accept"
    /\ AtMost(promised[acceptor], message.ballot)
    /\ LET vote == [ballot |-> message.ballot, value |-> message.value]
       IN /\ promised' = [promised EXCEPT ![acceptor] = message.ballot]
          /\ accepted' = [accepted EXCEPT ![acceptor] = vote]
          /\ votes' = [votes EXCEPT ![acceptor] = @ \cup {vote}]
    /\ Send([type |-> "accepted", from |-> acceptor,
             ballot |-> message.ballot, value |-> message.value])
    /\ UNCHANGED <<counter, round, submitted, replies, repliedBefore>>

Reply(director) ==
    LET current == round[director]
    IN /\ current.phase = ACCEPT
       /\ \E quorum \in Quorums : \A acceptor \in quorum :
            [type |-> "accepted", from |-> acceptor,
             ballot |-> current.ballot, value |-> current.value] \in messages
       /\ replies' = [replies EXCEPT ![current.change] = @ \cup {current.value}]
       /\ round' = [round EXCEPT ![director] = NoRound]
       /\ UNCHANGED <<messages, promised, accepted, counter, submitted,
                      repliedBefore, votes>>

Next == \/ \E change \in Changes : Submit(change)
        \/ \E director \in Directors, change \in Changes : Prepare(director, change)
        \/ \E acceptor \in Directors, message \in messages : Promise(acceptor, message)
        \/ \E director \in Directors : Propose(director)
        \/ \E acceptor \in Directors, message \in messages : Accept(acceptor, message)
        \/ \E director \in Directors : Reply(director)

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------
(* Properties *)

AllVotes == UNION {votes[acceptor] : acceptor \in Directors}

Chosen(vote) ==
    \E quorum \in Quorums : \A acceptor \in quorum : vote \in votes[acceptor]

ChosenVotes == {vote \in AllVotes : Chosen(vote)}

OneValuePerBallot ==
    \A first, second \in AllVotes :
        first.ballot = second.ballot => first.value = second.value

ChosenExtended ==
    \A chosen \in ChosenVotes, vote \in AllVotes :
        Below(chosen.ballot, vote.ballot) => IsPrefix(chosen.value, vote.value)

RepliedChosen ==
    \A value \in AllReplies : \E vote \in ChosenVotes : vote.value = value

Linearizable ==
    \A change \in Changes : \A value \in replies[change] :
        /\ Contains(value, change)
        /\ \A earlier \in repliedBefore[change] : IsPrefix(earlier, value)

ExactlyOnce == \A vote \in ChosenVotes : NoDuplicates(vote.value)

NoFabrication ==
    \A vote \in AllVotes : \A position \in 1..Len(vote.value) :
        vote.value[position] \in submitted

=============================================================================
