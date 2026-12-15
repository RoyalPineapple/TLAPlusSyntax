(* --algorithm Substring
  variables b \in Corpus, n = Len(b), f = [index \in 0..2*n |-> nil], i = nil, j = 1, k = 0;
  define
    Corpus == Seq(CharacterSet)
    nil == -1
  end define;
  begin
    L3: while j < 2 * n do
      L6: while i > nil /\ b[j] # b[k + i + 1] do
        L7: if b[j] < b[k + i + 1] then L8: k := j - i - 1 end if;
        L9: i := f[i]
      end while;
      L10: if i = nil /\ b[j] # b[k + i + 1] then
        L11: if b[j] < b[k + i + 1] then L12: k := j end if;
        L13: f[j-k] := nil
      else
        L14: f[j-k] := i + 1
      end if;
      LVR: j := j + 1
    end while
  end algorithm;
*)
