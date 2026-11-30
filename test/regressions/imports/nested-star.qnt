module Inner {
  const N: int

  var x: int
}

module Bridge {
  import Inner(N = 2).*
}

module NestedMain {
  import Bridge.*

  var w: int

  val ok = w >= 0
}
