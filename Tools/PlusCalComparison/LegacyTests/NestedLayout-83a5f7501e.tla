(*--algorithm NestedLayout {
  variables x = 0;
  {
    Select:
      if (TRUE)
      {
        with (pick = 1) {
          x := pick;
        };
      }
      else {
        either {
          Branch:
            x := 2;
        }
        or
        {
          x := 3;
        };
      };
  }
} *)
