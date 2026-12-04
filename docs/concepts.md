# Concepts

The vocabulary and rules agreed so far. Specifications use exactly these words.

Status: working draft. Items marked **Open** are not decided.

## Roles

### Public endpoints

- **Writer**: what an application appends records through. It exists while its proposer is active.
- **Reader**: what an application reads committed entries through. It never sees an entry that is not committed.

### Internal roles

- **Director**: for a group, gets a new term, fences the acceptors, chooses the best log and starts a proposer. It runs on a server or in a client.
- **Proposer**: holds one term, recovers the log, orders entries and sends them to the acceptors. It runs on a server or in a client. Its state is `no`, `recovering` or `active`.
- **Acceptor**: durably stores the log, refuses lower terms and counts toward quorums. Servers only.
- **Learner**: copies committed entries and does not count toward quorums. Servers only.

### Participants

A **participant** is a server with a part in one group. Per group it has:

- **Membership**: `not_member`, `learner` or `acceptor`.
- **Proposer**: whether it runs the group's proposer.

A client is never a participant: it uses a writer or reader, and may run the director and the proposer, but never stores the log.

Roles are not processes. One server can be an acceptor in one group and run the proposer of another.

## Modes

Modes name where roles run. They use the same protocol.

- **Hosted**: a server runs the proposer. Applications send it requests. The director runs separately.
- **Direct**: a client runs the director and the proposer, and writes directly to the acceptors.

Only one proposer can commit new entries in a group at a time. An older proposer may still run without knowing it was replaced; acceptors refuse it once fenced.

## Things

- **Group**: one log, its configuration and its participants.
- **Configuration**: the acceptors and `W`, the number that must store an entry. The fence quorum is derived: `F = N - W + 1`, where `N` is the number of acceptors.
- **Term**: a number. A larger term is newer. A term is used by at most one proposer, ever.
- **Record**: data an application appends. Its contents mean nothing to Aucis.
- **Entry**: a record with a place: term, offset and record. An entry keeps the term it was created in.
- **Offset**: an entry's place in the log, from 0, without gaps.
- **Log**: a list of entries. The logs of acceptors may differ at the end.
- **Committed position**: every entry before it is committed. It only moves forward.

## Director state

Per group: the group id, the latest term, and the configuration.

- The group id is never reused.
- The director keeps it in **state storage**, which must read the state and update it atomically, only if it has not changed since it was read. A saved update is never lost.
- State storage is chosen by the deployment: external storage (for example etcd, ZooKeeper or Kubernetes), an optional built-in Raft or Paxos group, or a local disk.
- The state is not changed by normal writes.
- Not in the director state: the committed position, the acceptors' last entries, health, and the current proposer.

A group's term is never the internal term or ballot of the state storage.

## Changing the proposer

1. **New term**: the director saves a higher term in state storage before anything else.
2. **Fence**: each acceptor durably records the term, refuses lower ones, and replies with its last entry. The director waits for `F` replies.
3. **Choose**: the best log among those replies is the one with the highest last entry, comparing term first, then offset.
4. **Start**: the director starts at most one proposer for the term, with the best log's position.
5. **Recover**: the proposer makes enough acceptors match the best log.
6. **Takeover**: the proposer appends an empty entry in its term. Once `W` acceptors have it, everything before it is committed and the proposer is active.

A proposer appends no records before takeover. A crashed director that cannot tell how far it got starts again with a higher term.

## Committing

Proposed, not yet checked:

1. An acceptor accepts an entry only if it has not been fenced with a higher term, and its log matches the proposer's up to that entry.
2. An acceptor saves an entry durably before replying.
3. An entry of the proposer's own term is committed once `W` acceptors have saved it. Every entry before it is committed too.
4. An entry of an older term is never committed by counting copies. It is committed when a later entry of the current term is.

## A record's life

- **Proposed**: the proposer gave it a term and offset, making it an entry.
- **Durable**: saved on one acceptor. Not yet committed.
- **Committed**: never lost or changed, within the failures covered.
- **Acknowledged**: the writer told the application it is committed.
- **Unknown**: the application has no answer. The entry may be committed, may be committed later, or may be dropped. Unknown is never reported as failed.
- **Dropped**: left out by a later takeover. It can never be committed.

## Open

- Must one writer's records commit in order, without gaps?
- Must a wiped acceptor rejoin with a new identity?
- Does every change of configuration need a new term?
- When a proposer looks healthy, should the director refuse to replace it unless forced?
- Recovery by a client proposer that stores no log.
- Learners and their configuration.
