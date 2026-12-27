#! /bin/sh

if [ ! -e tt ]; then
    cp -R /ttsetup/tt-support-tools tt
    cd tt && git pull && cd ..
elif [ ! -f tt/tt_tool.py ]; then
    echo "Initialise the tt submodule with: git submodule update --init tt"
fi
