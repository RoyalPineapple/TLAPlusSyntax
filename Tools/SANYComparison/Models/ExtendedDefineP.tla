---- MODULE ExtendedDefineP ----
EXTENDS Naturals
  ---- MODULE Auxiliary ----
  CONSTANT Arg
  ArgValue == Arg
  ====
  ---- MODULE PrivateImport ----
  Imported == 4
  ====
(* --algorithm ExtendedDefineP
  variables x = 0;
  define
    LOCAL Hidden == 1
    LOCAL -. value == value
    RECURSIVE F(_)
    F(i) == IF i = 0 THEN 1 ELSE F(i - 1)
    ASSUME Law == TRUE
    ASSUME TRUE
    Alias == INSTANCE Auxiliary WITH Arg <- Hidden
    INSTANCE Auxiliary WITH Arg <- Hidden
    LOCAL Private == INSTANCE Auxiliary WITH Arg <- Hidden
    LOCAL INSTANCE PrivateImport
    Following == F(ArgValue) + Private!ArgValue + Imported
  end define;
  begin Start: skip; end algorithm; *)
====
