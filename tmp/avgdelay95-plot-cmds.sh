#!/usr/bin/env bash
#

# dump confidence interval plot commands
#
# data files used with these commands should be in the format:
# 1 width1 lb1
# 1 width1 ub1
#  <empty line>
# 2 width2 lb2
# 2 width2 ub2
#  <empty line>
#  :
#  :

# scripts must be able to declare their metric type so data processing cat take 
# place out of the repo tree
metrictype="`readlink "${0}"`"
metrictype="${metrictype##*/}"
metrictype="${metrictype%-plot-cmds.sh}"
# FIXME:  this config doesn't work well because a single plot-cmds.sh script for
# two different metric type plays merry hell with grader.sh in docker environments
metrictype=blockci
case "${metrictype}" in
	overlaidci* ) xcol=2 ; alpha=af; X='$2' ;;
	*  ) xcol=1 ; alpha=00; X='$1' ;;
esac

case "${1}" in --type ) echo "${metrictype}"; exit 0 ;; esac

# usage: cib-*-plots-cmds.sh Vars.sh [metric [exper]]
# ./cib-overlaid-plots-cmds.sh Vars.sh [metric [exper]] puts all the plots over each
#   other with a little bit of transparency
#
# ./cib-blocked-plots-cmds.sh Vars.sh [metric [exper]] blocks the output
#   other with a little bit of transparency
#
# If metric or exper are not provided, they default to __m__ and __x__x for eventual
# sed-ing by the assignment logic.

set -e
source "${1}"
shift

metric=${1:-__m__}
exper=${2:-__x__}


test -n "${CIB_RSAMPLE}" && echo CIB_RSAMPLE=${CIB_RSAMPLE}


# See note in FIXME, what is the basis for forming these grey areas?
#	lbound with filledcurves below x1 lc rgbcolor "0xdf101010" notitle, \\
#	ubound with filledcurves above x2 lc rgbcolor "0xdf101010" notitle, \\
cat <<EoT
unset xtics
unset xlabel
unset yzeroaxis
plot \\
	"${metric}-${exper}-gold.dat" using (${X}):3 with lines lc rgbcolor "0x${alpha}00ff00" title sprintf( "CORRECT N=%d",GOLD_RUNS), \\
EoT

case "${xcol}/${CIB_RSAMPLE}" in 
	1/[1-9]* ) X='$1+CIB_RSAMPLE' ;;
	1/ ) X='$1+GOLD_RUNS' ;;
esac
c=0
rec=255
dec=51
for exseed in ${EXAMPLE_SEEDS} ; do 
	v=`printf "%2x" $rec`
	case "${c}" in
		0 ) cat <<EoT
	"_${metric}-${exper}-${exseed}-${EXAMPLE_RUNS}.dat" using (${X}):3 with lines lc rgbcolor "0x${alpha}0000${v}"  title sprintf( "CORRECT N=%d (%d Seeds)", EXAMPLE_RUNS, EXAMPLE_N ), \\
EoT
			;;
		* ) cat <<EoT
	"_${metric}-${exper}-${exseed}-${EXAMPLE_RUNS}.dat" using (${X}):3 with lines lc rgbcolor "0x${alpha}0000${v}"  notitle, \\
EoT
			;;
	esac
	rec=`expr $rec - $dec`
	c=`expr $c + 1`
	case "${xcol}/${CIB_RSAMPLE}" in 
		1/[1-9]* ) X='$1+CIB_RSAMPLE+CIB_RSAMPLE*'"$c" ;;
		1 ) X='$1+GOLD_RUNS+EXAMPLE_RUNS*'"$c" ;;
	esac
done
case "${xcol}/${CIB_RSAMPLE}" in 
	1/[1-9]* ) X='$1+CIB_RSAMPLE+CIB_RSAMPLE*EXAMPLE_N' ;;
	1 ) X='$1+GOLD_RUNS+EXAMPLE_RUNS*EXAMPLE_N' ;;
esac
cat <<EoT
    "_${metric}-${exper}-0-0.dat" using (${X}):3 with lines lc rgbcolor "0x${alpha}ff0000"  title 'SIM N=0 results'
EoT

