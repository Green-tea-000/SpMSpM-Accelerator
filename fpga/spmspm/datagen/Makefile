all: sim_mt

sim_mt: data_dir
	g++ -std=c++17 -lstdc++ -W -Wall -g -O2 merge_tree_sim.cc util.cc -o merge_tree_sim

alveo_mt: data_dir
	g++ -std=c++17 -lstdc++ -W -Wall -g -O2 merge_tree_alveo.cc util.cc -o merge_tree_alveo

data_dir:
	mkdir -p mtdata

run:
	./merge_tree_sim
