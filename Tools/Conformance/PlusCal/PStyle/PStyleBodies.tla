---- MODULE PStyleBodies ----
EXTENDS Naturals

(* --algorithm Counter
  variables x = 0, y = 0
  define
    Limit == 3
  end define;
  begin
  Loop: while x < Limit do
    with step = 1, next \in {x + step} do
      if next = 1 then
        x := x + step
      elsif next = 2 then
        x := next;
      else
        x := Limit
      end if
    end with;
    y := x
  end while
  end algorithm
*)

====
