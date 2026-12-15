(*--algorithm Definitions {
  variables count = 0;
  define {
    Limit == 3
    PlusOne(n) == n + 1
  };
  {
    Step: while (count < Limit) {
      count := count + 1;
    };
  }
} *)
