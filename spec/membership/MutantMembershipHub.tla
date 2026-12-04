------------------------------ MODULE MutantMembershipHub ------------------------------
(* Broken on purpose: every member gossips only to one hub, which gossips to  *)
(* nobody, so news never reaches the other members.                           *)
EXTENDS Membership
Hub == CHOOSE h \in Members : TRUE
ExchangeToHub(s, q) == q = Hub /\ s # Hub /\ Exchange(s, q)
=============================================================================
