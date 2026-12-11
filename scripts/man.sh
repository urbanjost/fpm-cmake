#!/bin/bash
cd $(dirname $0)/../docs-in
mkdir -p man/man1
for NAME in *.man
do
   SHORT=$(basename $NAME .man)
   echo "$NAME ==> man/man1/$SHORT.1"
   txt2man -t fpm-cmake -s 1 -v "Fortran Package Manager" $NAME > ../man/man1/$SHORT.1
   man -Thtml ../man/man1/$SHORT.1 > ../docs/$SHORT.1.html
done
exit
