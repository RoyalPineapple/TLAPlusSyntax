(* --algorithm Queens
  variables todo = {<<>>}; sols = {}
  begin
    nxtQ: while todo # {} do
      with queens \in todo,
           next = Len(queens) + 1;
           cols = {c \in 1..N : ~ \E r \in 1..Len(queens) : queens[r] = c},
           exts = {Append(queens, c) : c \in cols}
      do
        if (next = N) then
          todo := todo \ {queens};
          sols := sols \cup exts
        else
          todo := (todo \ {queens}) \cup exts
        end if
      end with
    end while
  end algorithm
*)
