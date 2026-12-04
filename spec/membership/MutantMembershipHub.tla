------------------------------ MODULE MutantMembershipHub ------------------------------
(* Broken on purpose: every server gossips only to one hub, which gossips to  *)
(* nobody, so news never reaches the other servers.                           *)
EXTENDS Membership
Hub == CHOOSE h \in Servers : TRUE
ExchangeToHub(s, q) == q = Hub /\ s # Hub /\ Exchange(s, q)
=============================================================================
