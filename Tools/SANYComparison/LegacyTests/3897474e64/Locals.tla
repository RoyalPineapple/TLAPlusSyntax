---- MODULE Locals ----
X == LET One == LET Inner == 1 IN Inner
         Two == One + 1
     IN One + Two
After == 3
====
