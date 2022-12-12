#ifndef __MERGE_NODE__
#define __MERGE_NODE__

#include <deque>
#include <cassert>
#include "data_type.h"
#include "spmspm_config.h"
#include "merge_fifo.h"
#include "merge_network.h"

namespace spmspm {

    enum MergeNodeFIFOType {
        kMergeNodeFIFOInA,
        kMergeNodeFIFOInB,
        kMergeNodeFIFOOut
    };

    class MergeNode {
    private:
        std::vector<MergeFIFO *> input_fifos_a_;
        std::vector<MergeFIFO *> input_fifos_b_;
        std::vector<MergeFIFO *> output_fifos_;

        int *credit_in_;
        int *credit_out_a_;
        int *credit_out_b_;
        int credit_counter_;

        std::vector<COOTuple *> regs_a_;
        std::vector<COOTuple *> regs_b_;
        std::vector<COOTuple *> regs_min_;

        MergeNetwork *merge_network_;

        bool finish_flag_;
        int finish_counter_;

        // number of tuples that can be output each cycle
        int n_tuples_per_cycle_;

        // e.g. n_tuples_per_cycle_ = 8
        //   dequeue_[i].second = 0...7  => input_fifos_a_
        //   dequeue_[i].second = 8...15 => input_fifos_b_
        std::deque<std::pair<ClkCycleType, int>> dequeue_;

        std::deque<std::pair<ClkCycleType, int>> updated_credit_out_a_;
        std::deque<std::pair<ClkCycleType, int>> updated_credit_out_b_;
        std::deque<std::pair<ClkCycleType, int>> updated_credit_counter_;

        // e.g. n_tuples_per_cycle_ = 8
        //   updated_regs[i].second.first = 0...7   => regs_a_
        //   updated_regs[i].second.first = 8...15  => regs_b_
        //   updated_regs[i].second.first = 16...23 => regs_min_
        std::deque<std::pair<ClkCycleType, std::pair<int, COOTuple*>>> updated_regs_;

        std::deque<std::pair<ClkCycleType, bool>> updated_finish_flag_;
        std::deque<std::pair<ClkCycleType, int>> updated_finish_counter_;

        ClkCycle *clk_cycle_;

    public:
        MergeNode(SpMSpMConfiguration &config, int tpc, ClkCycle *c);
        ~MergeNode();

        void AddFIFO(MergeFIFO *fifo, MergeNodeFIFOType ftype);
        void AddCreditIn(int *c);
        void AddCreditOutA(int *c);
        void AddCreditOutB(int *c);
        void ConstructMergeNode();

        void Evaluate();
        void Update();
    };

} // name space spmspm

#endif // !__MERGE_NODE__
