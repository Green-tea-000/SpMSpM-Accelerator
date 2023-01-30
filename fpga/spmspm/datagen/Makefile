all: sim_mt

sim_mt: data_dir
	g++ -std=c++17 -lstdc++ -W -Wall -g -O2 merge_tree_sim.cc -o merge_tree_sim

data_dir:
	mkdir -p mtdata

run:
	./merge_tree_sim
