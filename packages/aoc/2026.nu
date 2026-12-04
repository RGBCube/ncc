use std [
  repeat
  "assert equal"
]

def product [limit: int] {
  let items = $in

  if $limit == 0 {
    return [[]]
  }

  $items
  | product ($limit - 1)
  | each --flatten {|prefix| $items | each {|item| [...$prefix $item] }
  }
}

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

def year2026-day03-part1 []: string -> int {
  year2026-day03-part2 --no-flip
}

def year2026-day03-part2 [--no-flip]: string -> int {
  let grid = $in | lines | each { split chars }

  let length = $grid | length
  $grid | each { assert equal $length ($in | length) "grid must be a square" }

  $grid | enumerate | each --flatten {|ix|
    let x = $ix.index

    $ix.item | enumerate | each --flatten {|iy|
      let y = $iy.index

      # check each possible square from this position to bottom right
      let offset = [$x $y] | math max | $length - $in # the amount to search in either direction

      # nushell 1..<0 is [1] which is retarded so we have to correct it
      # NB: rust has 1..0 as [] which is sane and the correct way
      #
      # start at one so a single # isn't considered a square
      (if $offset == 0 { [] } else { 1..<$offset }) | each --flatten {|offset|
        # non-inclusive because if we include it, then 0 and
        # $offset flipsets are the exact same and we count twice
        if $no_flip { [0] } else { 0..<$offset } | each --flatten {|flipset|
          let top_left     = $grid | get ($x           + $flipset) | get ($y                     ); if $top_left     != "#" { return [] }
          let top_right    = $grid | get ($x + $offset           ) | get ($y           + $flipset); if $top_right    != "#" { return [] }
          let bottom_left  = $grid | get ($x                     ) | get ($y + $offset - $flipset); if $bottom_left  != "#" { return [] }
          let bottom_right = $grid | get ($x + $offset - $flipset) | get ($y + $offset           ); if $bottom_right != "#" { return [] }

          # [{ x: $x, y: $y, offset: $offset, flipset: $flipset }]
          [true] # faster
        }
      }
    }
  }
  | length
}

def year2026-day04-part1 []: string -> int {
  lines
  | each {|line|
    for len in 1.. {
      mut template = "?" | repeat $len
      mut fail = false

      for part in ($line | split chars | window $len --stride $len --remainder) {
        for c in ($part | enumerate) {
          match [($template | get $c.index), $c.item] {
            [_   , "?" ] => {                                                 }
            ["?" , $can] => { $template = $template | upsert $c.index $c.item }
            # or:              continue 'len, if nu had labeled continue
            [$tar, $can] => { $fail = $fail or ($tar != $can)                 }
          }
        }
      }

      if not $fail { return $len }
    }

    error make { msg: "unreachable" }
  }
  | math sum
}

def year2026-day04-part2 []: string -> int {
  str replace --all "\n" ""
  | year2026-day04-part1
}

def year2026-day05 []: string -> record<part1: number, part2: number> {
  let buttons = split row " "
  | each { match ($in | str substring 1..<-1) {
    "oct"                                       => {|x| $x | format number --no-prefix | get octal      | into int   }
    $rule if (try { $rule | into int }) != null => {|x| $"($x | into string)($rule)"                    | into int   }
    "bksp"                                      => {|x|                                        $x /  10 | math floor }
    $rule if $rule starts-with "/"              => {|x| $rule | str substring 1.. | into int | $x / $in | math floor }
    $rule if $rule starts-with "*"              => {|x| $rule | str substring 1.. | into int | $x * $in              }
    $rule => {|x|
      let parts = $rule | split row --number 2 "->"

      $x | into string | str replace --all ($parts.0) ($parts.1) | into int
    }
  } }

  {
    part1: ($buttons
    | product 3
    | each { reduce --fold 0 {|fn, acc| do $fn $acc } }
    | uniq
    | math sum)

    part2: (do {
      mut seen = []
      mut fresh = [0]

      while ($fresh | is-not-empty) {
        $fresh = $fresh
        | each --flatten {|value| $buttons | each {|button| do $button $value } }
        | where { $in <= 9999 }
        | uniq
        | where { $in not-in $seen }

        $seen ++= $fresh
      }

      $seen | math sum
    })
  }
}

def year2026-day05-part1 []: string -> int {
  year2026-day05 | get part1
}

def year2026-day05-part2 []: string -> int {
  year2026-day05 | get part2
}
