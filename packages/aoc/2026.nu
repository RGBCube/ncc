use std repeat

def year2026-day01-part1 []: string -> int {
  lines
  | uniq --count
  | sort-by count
  | last 3
  | get value
  | each { into int }
  | reduce {|acc, next| $acc * $next }
}

def year2026-day01-part2 []: string -> int {
  lines
  | uniq --count
  | sort-by count
  | first 3
  | get value
  | each { into int }
  | reduce {|acc, next| $acc * $next }
}

def year2026-day02-part1 []: string -> int {
  split chars
  | reduce --fold { next6: [ r o y g b v ], moved: 0 } {|next, acc|
    let moved = $acc.next6 | skip 1 | take until { $in == $next } | length | $in + 1

    {
      next6: (($acc.next6 | skip $moved) ++ ($acc.next6 | take $moved))
      moved: ($acc.moved + $moved)
    }
  }
  | get moved
}

def year2026-day02-part2 []: string -> int {
  split chars
  | uniq --count
  | sort-by {|it| "rvbgyo" | str index-of $it.value }
  | reduce --fold [] {|next, acc| $acc ++ ($next.value | repeat $next.count) }
  | str join
  | year2026-day02-part1
}
