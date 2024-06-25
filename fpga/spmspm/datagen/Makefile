all: spmcalc

sim_mt: mtdata_dir
	g++ -std=c++17 -lstdc++ -W -Wall -g -O2 merge_tree_sim.cc util.cc -o merge_tree_sim

alveo_mt: mtdata_dir
	g++ -std=c++17 -lstdc++ -W -Wall -g -O2 merge_tree_alveo.cc util.cc -o merge_tree_alveo

spmgen: spmdata_dir
	g++ -std=c++17 -lstdc++ -W -Wall -g -O2 spmgen.cc util.cc -o spmgen

spmcalc: spmdata_dir
	g++ -std=c++17 -lstdc++ -W -Wall -g -ffloat-store -frounding-math -fsignaling-nans -fno-fast-math spmcalc.cc util.cc -o spmcalc

mtdata_dir:
	mkdir -p mtdata

spmdata_dir:
	mkdir -p spmdata

run:
	./spmgen
