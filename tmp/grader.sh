#!/usr/bin/env bash

ASSIGNNAME="elevatorgaps"
EXPERPARAMS="floors vators g b a"
exA="5,3,35,30,20" 
exB="50,10,52,30,10" 
#...
#...
#...
EXPERNAMES="exA,exB,exX,exY,exZ"
EXPERS="exA exB"
METRICS="stops maxq95 maxq95w maxq95c avgdelay95 avgdelay95w avgdelay95c reps"
GOLD_SEED=2615595
GOLD_RUNS=500
EXAMPLE_SEEDS="1818 596 42"
EXAMPLE_N=3
EXAMPLE_RUNS=200
GRADE_SEED=6882272
GRADE_RUNS=300
CIB_RSAMPLE=50


_experiment_values()
{
	if test "${EXPERNAMES/${1}/}" != "${EXPERNAMES}" ; then
		echo "${!1}"
	else
		echo "${1}"
	fi
}

unpack_experiment()
{
	test -z "${EXPERPARAMS}" && { echo >&2 "unpack_experiment requires EXPERPARAMS in environment." ; exit 1; }
	local rem="`_experiment_values "${1}"`"
	for v in ${EXPERPARAMS}; do 
		echo -n "${2} ${v}=${rem%%,*};" " "
		rem=${rem#*,}
	done
	test "${rem#,*}" != "${rem}" && { echo >&2 "misconfigured experiment params for '${1}', lingering data." ; exit 1; }
}

sedsr_experiment_params()
{
	test -z "${EXPERPARAMS}" && { echo >&2 "sedsr_experiment_params requires EXPERPARAMS in environment." ; exit 1; }
	local rem="`_experiment_values "${1}"`"
	for v in ${EXPERPARAMS}; do 
		echo -n "-e s/__${v}__/${rem%%,*}/g" " "
		rem=${rem#*,}
	done
	test "${rem#,*}" != "${rem}" && { echo >&2 "misconfigured experiment params for '${1}', lingering data." ; exit 1; }
}

process_metric()
{
	local m="${1%%-*}"
	local m="${m#_}"
	local m="${m#_}"  # there may be up to two leading _'s
	local pcsh mtype
	if test -L "${m}-plot-cmds.sh" ; then
		pcsh=`readlink "${m}-plot-cmds.sh"`
		pcsh="${pcsh##*/}"
		mtype="${pcsh%-plot-cmds.sh}"
	elif test -x "${graderloc}/${m}-plot-cmds.sh" ; then
		mtype=`"${graderloc}/${m}-plot-cmds.sh" --type`
	fi
	case `type -t process_${mtype}`:`type -t "${graderloc}/process_${mtype}"` in
		*:file )
			./process_${mtype} "${1}"
			return 0
			;;
		function: )
			eval process_${mtype} "${1}"
			return $?
			;;
	esac
	echo >&2 "process_metric:  unknown metric type for '${m}'; is '${m}-plot-cmds.sh' properly configured?"
	exit 1
}

process_ecdf()
{
	lineswithdata "${1}" | sort -g | "${SIMGRADING}/ecdf" 
}

process_blockci()
{
	#
	case "${CIB_RSAMPLE}" in
		[1-9]* ) sort -R "${1}" | head -n "${CIB_RSAMPLE}" ;;
		* ) cat "${1}" ;;
	esac | awk '{ w=$NF - $1; printf( "%s\t%.12g\t%s\t%.12g\n", $1, ($NF==3 ? $2 : ($1+$2)/2.0), ($NF==3 ? $3 : $2), w ); }' |\
		sort -g -k 2,4 | tee k.dat |\
		awk '{ w=$3 - $1; printf( "%d %.12g %s\n%d %.12g %s\n\n", NR, w, $1, NR, w, $3 ); }'
}

process_overlaidci()
{
	process_blockci "${1}"
}

rubric_line_item()
{
	local i=`case $1:$2 in
		*:stops ) echo 0 ;; 
		*:reps ) echo 3 ;; 
		*:maxq95 ) echo 1 ;; 
		*:avgdelay95 ) echo 2 ;; 
		*:*95c|*95w) echo 1000 ;;
	esac`
	expr 3 + $i
}

experiment()
{
	local theSIM="${1}"
	local exper="${2}"
	local RUNS="${3}"
	local SEED="${4}"		
	local touchformattingfile="${5:-/dev/null}"
	local missingdata=0
	local residfmt="__residual-%s-%s-%d.%s"
	local residrand
	local residoutput

	eval "`unpack_experiment ${2} local`"

	local rstream="Random"
	case "${exper}"  in
		exX ) rstream="UniformEpsilon 0.3 0.1" ;;
		exY ) rstream="UniformEpsilon 0.8 0.15" ;;
		exZ ) rstream="UniformEpsilon 0.5 0.2" ;;
	esac

    for ((i=0; i<${RUNS}; i++)); do 
        test $(( $i % 50 )) -eq 0 && echo -n >&2 $i " "
        residrand=`printf ${5:-${residfmt}} $exper random $i dat 2>/dev/null`
        residoutput=`printf ${5:-${residfmt}} $exper output $i log 2>/dev/null`
		test_run -Q "${theSIM}" ${floors} ${vators} <(${rstream} $(( SEED + i )) ) ${g} ${b} ${a} |tee "${residrand}" \
                | tee "${residoutput}" \
                | "${SIMGRADING}/output-pipe" | tr '\n' ' '  
        echo
	done | ( run_checknumeric f5+ f5+ f5+ f5+ f5+ U  && touch "${touchformattingfile}" ) | awk \
            -v dat1=__stops-${exper}-$SEED-$RUNS.dat \
            -v dat2=__reps-${exper}-$SEED-$RUNS.dat \
            -v dat3=__maxq95-${exper}-$SEED-$RUNS.dat \
            -v dat4=__maxq95c-${exper}-$SEED-$RUNS.dat \
            -v dat5=__maxq95w-${exper}-$SEED-$RUNS.dat \
            -v dat6=__avgdelay95-${exper}-$SEED-$RUNS.dat \
            -v dat7=__avgdelay95c-${exper}-$SEED-$RUNS.dat \
            -v dat8=__avgdelay95w-${exper}-$SEED-$RUNS.dat \
            '{ \
				print $1 >dat1; \
				print $6 >dat2; \
				print $2, $3 >dat3; \
				print ($2+$3)/2 >dat4; \
				print $3-$2  >dat5; \
				print $4, $5 >dat6; \
				print ($4+$5)/2 >dat7; \
				print $5-$4  >dat8 }'
	echo ${RUNS} >&2

	for m in ${METRICS} ; do 
	    test `ncdat "__${m}-${exper}-${SEED}-${RUNS}.dat"` -ne ${RUNS} && missingdata=1   
	done

	export CIB_RSAMPLE
	for m in ${METRICS} ; do 
		for x in _${m}-${exper}-${SEED}-${RUNS}.dat ; do
			process_metric "_${x}" >${x}
		done
	done

	return ${missingdata}
}


###
# SIMS and usage should be defined before sourcing sim-lib.sh
###
SIMS=elevatorgaps
usage()
{
	cat <<EoT
ASSIGNMENT SPECIFIC OPTIONS 

  $ /assignment/specific/path/grader.sh . [RUNS [SEED]]

Where

  . is the SIM location (required first parameter)

  RUNS is the number of RUNS to use for SIM execution and plot generation

  SEED is a positive integer for a SEED to use for random file inputs

To retain residual data files to (maybe) assist in debugging, export

  $ export GRADER_SAVE_RESIDUALS=${SIMS}

EoT
}

# if SIMGRADING is unknown
test -z "${SIMGRADING}" -a -r ~khellman/SIMGRADING/sim-lib.sh && ~khellman/SIMGRADING/setup.sh ~khellman/SIMGRADING
if ! test -r "${SIMGRADING}/sim-lib.sh" ; then
	cat >&2 <<EoT
ERROR:  SIMGRADING is not in your environment or SIMGRADING/sim-lib.sh cannot
be found.  Have you followed the grader tarball setup.sh instructions on the
assignment's Wiki page?
EoT
	exit 1
fi

test -n "${SIMGRADING}" && source "${SIMGRADING}/sim-lib.sh"
source "${GRADERDIR}/grader-exec.sh"

set -e

RUNS=${1:-${GRADE_RUNS}}
SEED=${2:-${GRADE_SEED}}

tallydir=`create_tally_dir 1 TYPE=auto MAX=5 "Missing and truncated random.dat handled correctly"`
cat <<EoT |grader_msg 
Running SIM with non-existent trace file.  These runs should exit with non-zero
status and without OUTPUT lines...
EoT
set +e   # disregard exit status
for S in ${SIMS} ; do 
	tally_nonexist_tracefile "${tallydir}/dne-random" "${simloc}/SIM" 1 1 MISSINGRANDOM 1 1 1
	tally_truncated_tracefile "${tallydir}/trunc-random" "${simloc}/SIM" 10 10 TRUNCRANDOM_10 10 10 10
done




#tally_consist_dir=`create_tally_dir    2 TYPE=auto MAX=5 'SCALE=floor MAX' "All values for consistency check are correct."`
#test_sim_result()
#{
#	local exp=${1}
#	local got=${2}
#	local name=${3}
#	local hexp=${4}
#	local tallydir="${5}"
#	tally_mark_bad "${tallydir}/${name}"
#	if ! awk -v "e=${exp}" -v "g=${got}" 'BEGIN { if( sqrt((e-g)*(e-g)) > 1e-6 ) exit 1 ; else exit 0; }' ; then
#		grader_msg << EoT
#invocation
#  ${simloc}/SIM ${FLOORS} ${VATORS} TRACEFILE ${DAYS}
#should produce output value for '${name}' of ${hexp}, SIM produced '${got}' instead.
#EoT
#	else
#		tally_mark_good "${tallydir}/${name}"
#	fi
#	return 0
#}
#

tally_formatting_dir=`create_tally_dir 2 TYPE=auto MAX=4 'SCALE=floor MAX' "OUTPUT meets formatting requirements"`
tally_allresults_dir=`create_tally_dir 3 TYPE=auto MAX=5 'SCALE=floor MAX' 'SIM generates all results (no missing data points)'`
#FLOORS=5
#VATORS=500
#DAYS=1
#grader_msg <<EoT
#Testing with FLOORS=${FLOORS} ELEVATORS=${VATORS} DAYS=${DAYS} as a consistency
#check. Each person gets their own elevator (which is NOT the same as each
#elevator is used exactly once...). Should result in output of 
#  stops=2 maxq=0 avgdelay=0 stddelay=0 
#EoT
#test_run "${simloc}/SIM" ${FLOORS} ${VATORS} <("${SIMGRADING}/Random" ${SEED}) ${DAYS} | \
#	"${SIMGRADING}/output-pipe" | ( tr '\n' ' '; echo ) | \
#while read stops maxq avgdelay stddelay ; do
#	test_sim_result       2.00000  ${stops}     STOPS        2.00000 "${tally_consist_dir}"
#	test_sim_result       0        ${maxq}      MAXQ         0       "${tally_consist_dir}"
#	avgdelay=${avgdelay/-0.00000/0.00000}
#	avgdelay=${avgdelay/+0.00000/0.00000}
#	test_sim_result       0.00000  ${avgdelay}  AVGDELAY     0.00000 "${tally_consist_dir}"
#	test_sim_result       0.00000  ${stddelay}  STDDELAY     0.00000 "${tally_consist_dir}"
#done
#bad_consist_metrics=`find "${tally_consist_dir}" -name '*.bad' | while read b; do b="${b##*/}"; b="${b%.bad}"; echo ${b} ; done`
#if test -z "${bad_consist_metrics}" >/dev/null ; then
#	grader_msg <<EoT
#Consistency check FLOORS=${FLOORS} ELEVATORS=${VATORS} DAYS=${DAYS} passed.
#EoT
#else
#	grader_msg <<EoT
#Consistency checks for ${bad_consist_metrics} failed.  CTRL-C now to inspect temporary files.
#EoT
#	grader_keystroke
#fi
#echo

if on_gradescope_image ; then 
	create_tally_dir  4 TYPE=man MAX=10 "STOPS results for three experiments" >/dev/null
	create_tally_dir  5 TYPE=man MAX=10 "MAXQ95 results for three experiments" >/dev/null
	create_tally_dir  6 TYPE=man MAX=10 "AVGDELAY95 results for three experiments" >/dev/null
	create_tally_dir  7 TYPE=man MAX=10 "N results for three experiments" >/dev/null
fi

grader_msg <<EoT
Running several SIM experiments with varying FLOORS, ELEVATORS, and (g,b,a).  This
may take some time ...
If the test exits with a "checknumeric" error, then one of your OUTPUT values
is improperly formatted (or missing data has confused the format analysis).
EoT
set -e
missingdata=0
for S in ${EXPERS} ; do
	eval "`unpack_experiment ${S}`"
	grader_msg <<EoT
Running FLOORS=${floors} ELEVATORS=${vators} (g,b,a)=(${g},${b},${a})
EoT
	tally_mark_good "${tally_allresults_dir}/${S}"
	experiment "${simloc}/SIM" ${S} ${RUNS} ${SEED} "${tally_formatting_dir}/${S}.good"

	if test $? -gt 0 ; then 
		# missing data
		tally_mark_bad "${tally_allresults_dir}/${S}"
		grader_msg <<EoT
ERROR: missing data for experiment ${S}.
EoT
		grader_keystroke
	fi

	if ! test -f "${tally_formatting_dir}/${S}.good" ; then 
		# formatting issue, error message has been displayed by checknumeric
		tally_mark_bad "${tally_formatting_dir}/${S}"
		grader_keystroke
	fi

    grader_msg <<EoT
... generating comparison plots for ${S} ...
EoT
    for x in ${METRICS} ; do 
		gplotpdf ${x} ${S} ${RUNS} ${SEED} `rubric_line_item $S $x`
    done

	grader_cleanup_experiment ${missingdata} "${METRICS}" "${S}" "${RUNS}" "${SEED}"

    grader_save_residuals ${S}

done

grader_signoff ${RUNS} ${SEED}

