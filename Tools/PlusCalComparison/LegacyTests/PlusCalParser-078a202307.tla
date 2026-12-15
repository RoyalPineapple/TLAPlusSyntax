(*--algorithm Nested {
  variables tuple = <<0, (1 + 2)>>;
  {
    Advance: while ((count + 1) < 3) {
      tuple := "semi; comma, close )"
    }
  }
} *)
