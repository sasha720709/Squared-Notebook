# bash latex.sh <folder with .tex> <out folder> [part of a name]: sets each with the program that its first line names; says what LaTeX stumbles over.
one() { f=$1; o=$2; n=$(basename "$f" .tex); p=$(sed -n '1s/^% !TEX program = //p' "$f"); p=${p:-pdflatex}; mkdir -p "$o/$n"
  (cd "$o/$n" && cp "$f" . && timeout 100 "$p" -interaction=nonstopmode -file-line-error "$n.tex" > log.txt 2>&1); e=$(grep -aE "^(\./)?[^ ]+\.tex:[0-9]+: |^! " "$o/$n/log.txt" | sort | uniq -c | head -4 | cut -c1-230)
  m=$(grep -a "Missing character" "$o/$n/$n.log" 2>/dev/null | sort | uniq -c | sort -rn | head -3 | cut -c1-120)
  [ -f "$o/$n/$n.pdf" ] || echo "NO PDF $n ($p)"; [ -n "$e$m" ] && printf '%s (%s)\n%s\n%s\n' "$n" "$p" "$e" "$m"; }
export -f one; ls $1/*${3}*.tex | xargs -P 6 -I{} bash -c 'one "$1" "$2"' _ {} "$2" | grep -v '^$'
