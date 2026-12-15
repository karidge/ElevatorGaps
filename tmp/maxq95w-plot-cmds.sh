#!/usr/bin/env bash
#
# dump ecdf curve plot commands for an arbitrary assignment metric
#
# data files used with these commands should be in the format:
# x1 1/n
# x2 2/n
# :
# :
# xn n/n

# scripts must be able to declare their metric type so data processing cat take 
# place out of the repo tree
case "${1}" in --type ) echo ecdf ; exit 0 ;; esac

# usage: ecdf-plots-cmds.sh Vars.sh [metric [exper]]
# ./ecdf-plots-cmds.sh Vars.sh [metric [exper]]
#
# If metric or exper are not provided, they default to __m__ and __x__ for eventual
# sed-ing by the assignment logic.

# 	'' using (\$1-hsmall):2 with lines dt 2         lc rgbcolor "0xb5202020" title "small diff",\\
# 	'' using (\$1+hsmall):2 with lines dt 2         lc rgbcolor "0xb5202020" notitle,\\
# 	'' using (\$1-hmed):2   with lines dt 4         lc rgbcolor "0xaf303030" title "medium diff",\\
# 	'' using (\$1+hmed):2   with lines dt 4         lc rgbcolor "0xaf303030" notitle,\\
# 	'' using (\$1-hbig):2   with lines dt 4         lc rgbcolor "0xaf404040" title "big diff",\\
# 	'' using (\$1+hbig):2   with lines dt 4         lc rgbcolor "0xaf404040" notitle,\\

set -e
source "${1}"
shift

metric=${1:-__m__}
exper=${2:-__x__}

cat <<EoT
set ylabel "(Empirical) F(x)" rotate by 90
plot \\
    \$FilledEx  using 1:2:3 with filledcurves lc rgbcolor "0xbb101010" notitle,\\
	0.5                     with dots         lc rgbcolor "0x00000000" notitle,\\
    \$GoldData              with points pt 7 ps 0.3 lc rgbcolor "blue" title sprintf( "CORRECT N=%d", GOLD_RUNS ),\\
EoT

rec=255
dec=51
for exseed in ${EXAMPLE_SEEDS} ; do 
	v=`printf "%2x" $rec`
	case "${rec}" in
		255 ) cat <<EoT
	"-" with lines lc rgbcolor "0x000000${v}"  title sprintf( "CORRECT N=%d (%d Seeds)", EXAMPLE_RUNS, EXAMPLE_N ), \\
EoT
			;;
		* ) cat <<EoT
	"-" with lines lc rgbcolor "0x000000${v}"  notitle, \\
EoT
			;;
	esac
	rec=`expr $rec - $dec`
done
cat <<EoT
    "_${metric}-${exper}-0-0.dat"                      with lines lc rgbcolor "0x00ff0000"  title 'SIM N=0 results'
EoT

