module Lib {
  const N: int

  var v: int

  action init = v' = N
  action step = v' = v
}

module UnMain {
  import Lib(N = 1).*

  val ok = v >= 0
}
