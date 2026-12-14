set encoding iso_8859_1
set terminal pdf size 8,5

set datafile separator ";"
set datafile commentschars ""
set key autotitle columnheader
set key left top

set xlabel 'Call Tree Depth'
set ylabel ylabel_label

set out outputfile

plot for [i=0:nvariants-1] \
    inputfile u 1:(column(2+i*2)) w linespoint lc i+1 title columnheader(2+i*2), \
     for [i=0:nvariants-1] \
    inputfile u 1:(column(2+i*2)-column(3+i*2)):(column(2+i*2)+column(3+i*2)) \
    w filledcurves lc i+1 notitle fs transparent solid 0.5

unset output
