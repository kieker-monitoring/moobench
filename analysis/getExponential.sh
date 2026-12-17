function getSum {
  awk '{sum += $1; square += $1^2} END {print "Average: "sum/NR" Standard Deviation: "sqrt(square / NR - (sum/NR)^2)" Count: "NR}'
}

function getMinMax {
  awk 'NR == 1 {min = max = $1} 
     $1 < min {min = $1} 
     $1 > max {max = $1} 
     END {print "Min ", min, "Max ", max}'
}

function getFileAverages {
  folder=$1
  resultsfolder=$2

  sizes=$(ls | grep results- | awk -F'-' '{print $2}' | tr -d ".zip" | sort -n)
  for size in $sizes; do
    unzip $folder/results-$size.zip
    variants=$(ls $folder | grep raw | awk -F'[-.]' '{print $4}' | sort | uniq)
    for variant in $variants; do
      for file in $(ls $1/raw-*-$variant.csv); do
        fileSize=$(cat $file | wc -l)
        afterWarmup=$(($fileSize / 2))
        average=$(tail -n $afterWarmup $file | awk -F';' '{print $2}' | getSum | awk '{print $2}')
        echo $variant";"$size";"$average
      done
    done >> $resultsfolder/duration_$framework.csv

    if awk -F';' '$3+0 != 0 {found = 1; exit} END {exit !found}' $folder/raw-*-*-*.csv; then
      for variant in $variants; do
        for file in $(ls $1/raw-*-$variant.csv); do
          minMax=$(awk -F';' '{print $3}' $file | getMinMax)
          min=$(echo $minMax | awk '{print $2/1000000}') # RAM in MB
          max=$(echo $minMax | awk '{print $4/1000000}')
          gcs=$(cat $file | awk -F';' '{sum+=$4} END {print sum}')
          echo $variant";"$size";"$min";"$max";"$gcs
        done
      done >> $resultsfolder/ram_$framework.csv
    fi
    
    if [ -f $folder/raw-energy.csv ]; then
      maxRange=0 # TODO: Should be obtained from measurement machine
      awk -F';' -v size=$size -v maxRange=$maxRange 'NR > 1 {
          split($1, parts, "[-.]")
          energy = $3 - $2
          if (energy < 0 && maxRange > 0) energy += maxRange
          print parts[4]";"size";"energy";"$4
        }' $folder/raw-energy.csv >> $resultsfolder/energy_$framework.csv
    fi

    echo "Written to $resultsfolder/duration_$framework.csv"
    cat $resultsfolder/duration_$framework.csv
    rm $folder/raw*
  done
}

function writeEvolutionHeader {
  framework=$1
  outputfile=$2
  unset TITLE
  source "$scriptdir/../frameworks/$framework/labels.sh" 2>/dev/null || true
  nvariants=$(echo $variants | wc -w)
  { echo -n "# depth;"
    for variant in $variants; do
      echo -n "${TITLE[$variant]:-$variant};stddev;"
    done
    echo
  } > $outputfile
}

function getDurationEvolution {
  framework=$1
  resultsfolder=$2
  variants=$(cat $resultsfolder/duration_$framework.csv | awk -F';' '{print $1}' | sort | uniq)
  sizes=$(cat $resultsfolder/duration_$framework.csv | awk -F';' '{print $2}' | sort -n | uniq)
  writeEvolutionHeader $framework $resultsfolder/evolution_$framework.csv
  for size in $sizes; do
    echo -n "$size;"
    for variant in $variants; do
      cat $resultsfolder/duration_$framework.csv | grep "^$variant;$size;" | awk -F';' '{print $3}' | getSum | awk '{print $2";"$5";"}' | tr -d "\n"
    done
    echo
  done >> $resultsfolder/evolution_$framework.csv
  
  echo "plotting $resultsfolder/evolution_$framework.csv'"
  gnuplot -e "inputfile='$resultsfolder/evolution_$framework.csv'" \
          -e "outputfile='$resultsfolder/graphs/evolution_$framework.pdf'" \
          -e "ylabel_label='Duration ns'" \
          -e "nvariants=$nvariants" \
          -c "$scriptdir/plotEvolution.plt"
}

function getRAMEvolution {
  framework=$1
  resultsfolder=$2
  variants=$(cat $resultsfolder/ram_$framework.csv | awk -F';' '{print $1}' | sort | uniq)
  sizes=$(cat $resultsfolder/duration_$framework.csv | awk -F';' '{print $2}' | sort -n | uniq)
  writeEvolutionHeader $framework $resultsfolder/evolution_ram_min_$framework.csv
  for size in $sizes; do
    echo -n "$size;"
    for variant in $variants; do
      cat $resultsfolder/ram_$framework.csv | grep "^$variant;$size;" | awk -F';' '{print $3}' | getSum | awk '{print $2";"$5";"}' | tr -d "\n"
    done
    echo
  done >> $resultsfolder/evolution_ram_min_$framework.csv
  gnuplot -e "inputfile='$resultsfolder/evolution_ram_min_$framework.csv'" \
          -e "outputfile='$resultsfolder/graphs/evolution_ram_min_$framework.pdf'" \
          -e "ylabel_label='RAM / MB'" \
          -e "nvariants=$nvariants" \
          -c "$scriptdir/plotEvolution.plt"
}

function getAbsoluteRAMEvolution {
  framework=$1
  resultsfolder=$2
  variants=$(cat $resultsfolder/ram_$framework.csv | awk -F';' '{print $1}' | sort | uniq)
  sizes=$(cat $resultsfolder/duration_$framework.csv | awk -F';' '{print $2}' | sort -n | uniq)
  writeEvolutionHeader $framework $resultsfolder/evolution_ram_max_$framework.csv
  for size in $sizes; do
    echo -n "$size;"
    for variant in $variants; do
      cat $resultsfolder/ram_$framework.csv | grep "^$variant;$size;" | awk -F';' '{print $4}' | getSum | awk '{print $2";"$5";"}' | tr -d "\n"
    done
    echo
  done >> $resultsfolder/evolution_ram_max_$framework.csv
  gnuplot -e "inputfile='$resultsfolder/evolution_ram_max_$framework.csv'" \
          -e "outputfile='$resultsfolder/graphs/evolution_ram_max_$framework.pdf'" \
          -e "ylabel_label='RAM / MB'" \
          -e "nvariants=$nvariants" \
          -c "$scriptdir/plotEvolution.plt"
}

function getGCEvolution {
  framework=$1
  resultsfolder=$2
  variants=$(cat $resultsfolder/ram_$framework.csv | awk -F';' '{print $1}' | sort | uniq)
  sizes=$(cat $resultsfolder/duration_$framework.csv | awk -F';' '{print $2}' | sort -n | uniq)
  writeEvolutionHeader $framework $resultsfolder/evolution_gc_$framework.csv
  for size in $sizes; do
    echo -n "$size;"
    for variant in $variants; do
      cat $resultsfolder/ram_$framework.csv | grep "^$variant;$size;" | awk -F';' '{print $5}' | getSum | awk '{print $2";"$5";"}' | tr -d "\n"
    done
    echo
  done >> $resultsfolder/evolution_gc_$framework.csv
  gnuplot -e "inputfile='$resultsfolder/evolution_gc_$framework.csv'" \
          -e "outputfile='$resultsfolder/graphs/evolution_gc_$framework.pdf'" \
          -e "ylabel_label='GC Count'" \
          -e "nvariants=$nvariants" \
          -c "$scriptdir/plotEvolution.plt"
}

function getEnergyEvolution {
  framework=$1
  resultsfolder=$2
  if [ ! -s $resultsfolder/energy_$framework.csv ]; then
    return
  fi
  variants=$(cat $resultsfolder/energy_$framework.csv | awk -F';' '{print $1}' | sort | uniq)
  sizes=$(cat $resultsfolder/energy_$framework.csv | awk -F';' '{print $2}' | sort -n | uniq)
  writeEvolutionHeader $framework $resultsfolder/evolution_energy_$framework.csv
  for size in $sizes; do
    echo -n "$size;"
    for variant in $variants; do
      cat $resultsfolder/energy_$framework.csv | grep "^$variant;$size;" | awk -F';' '{print $3/1000000}' | getSum | awk '{print $2";"$5";"}' | tr -d "\n"
    done
    echo
  done >> $resultsfolder/evolution_energy_$framework.csv
  gnuplot -e "inputfile='$resultsfolder/evolution_energy_$framework.csv'" \
            -e "outputfile='$resultsfolder/graphs/evolution_energy_$framework.pdf'" \
            -e "ylabel_label='Energy / J'" \
            -e "nvariants=$nvariants" \
            -c "$scriptdir/plotEvolution.plt"
}

function getFrameworkEvolutionFolder {
  folder=$1
  framework=$2
  resultsfolder=$3
  if [ ! -d $resultsfolder ]; then
    mkdir -p $resultsfolder
  fi
  mkdir -p $resultsfolder/graphs

  if [ ! -f $resultsfolder/duration_$framework.csv ]; then
    cd $folder
    pwd
    echo "" > $resultsfolder/duration_$framework.csv
    getFileAverages $1 $resultsfolder
  fi

  getDurationEvolution $framework $resultsfolder
  
  if [ -s $resultsfolder/ram_$framework.csv ]; then
    getAbsoluteRAMEvolution $framework $resultsfolder
    getRAMEvolution $framework $resultsfolder
    getGCEvolution $framework $resultsfolder
  fi
  
  getEnergyEvolution $framework $resultsfolder
}

function getFrameworkEvolutionFile {
  folder=$1
  framework=$2
  if [ -d $folder/exp-results-$framework/ ]; then
    resultsfolder=$start/results_depth
    getFrameworkEvolutionFolder $folder/exp-results-$framework/ $framework $resultsfolder
  fi

  if [ -d $folder/parallel-results-$framework/ ]; then
    resultsfolder=$start/results_threads
    getFrameworkEvolutionFolder $folder/parallel-results-$framework/ $framework $resultsfolder
  fi
}

if [ "$#" -lt 1 ]; then
  echo "ERROR: Please pass the folder where exp-results-Kieker, exp-results-OpenTelemetry and exp-results-inspectIT are"
  exit 1
fi

if [ ! -d $1 ]; then
  echo "ERROR: $1 should be a folder, but is not."
  exit 1
fi

if [[ "$1" != /* ]]; then
  echo "ERROR: Absolute path is required (PRs fixing the code for relative paths will be accepted)"
  return 1
fi

start=$(pwd)
scriptdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

for framework in Kieker-java inspectIT-java elasticapm-java Skywalking-java pinpoint-java Scouter-java OpenTelemetry-java OpenTelemetry-cpp OpenTelemetry-CSharp OpenTelemetry-go OpenTelemetry-PHP OpenTelemetry-python; do
  echo "Analysing $framework"
  getFrameworkEvolutionFile $1 $framework
done

cd $start
if [ -d $1/exp-results-Kieker-java ]; then
  echo "Plotting depth"
  gnuplot -e "type='depth'" -c plotExponential.plt
fi

if [ -d $1/parallel-results-Kieker-java ]; then
  echo "Plotting threads"
  gnuplot -e "type='threads'" -c plotExponential.plt
fi
