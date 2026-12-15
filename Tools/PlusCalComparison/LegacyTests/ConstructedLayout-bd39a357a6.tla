(*--algorithm Layout {
  define
  {
    Budget == 4
  }
  procedure Leaf(arg, initial = 0)
  {
    return;
  }
  procedure Relay()
  {
    call Leaf(1, 2);
    return;
  }
  fair process (Worker = 0)
  {
    call Relay();
  }
} *)
