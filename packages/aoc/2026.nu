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
