#ifndef __MERGE_NETWORK__
#define __MERGE_NETWORK__


#include <cassert>
#include <deque>
#include <cmath>
#include "data_type.h"
#include "clk_cycle.h"
#include "cas.h"
#include "merge_fifo.h"


namespace spmspm {

    class MergeNetwork {
    private:
        std::vector<COOTuple **> input_regs_;
        std::vector<MergeFIFO *> output_fifos_;
        std::vector<CAS *> cas_units_; // compare and swap units

        // pipeline registers inside CAS units are not counted
        // structure of pipeline_regs_ (e.g., n_tuples_per_cycle_ = 8)
        //   pipeline_regs_[0]...[2]: 1st line (connected to input_regs_[0])
        //   pipeline_regs_[3]...[5]: 2nd line (connected to input_regs_[1])
        //   ...
        //   pipeline_regs_[21]...[23]: 8th line (connected to input_regs_[7])
        std::vector<COOTuple *> pipeline_regs_;

        // e.g., n_tuples_per_cycle_ = 8
        //   sel_reg_ = 0 => store output data into output_fifos_[0-7]
        //   sel_reg_ = 1 => store output data into output_fifos_[8-15]
        int sel_reg_;

        // when tail_bundle_counter_ = 2 and a new bundle (the last tail bundle) is output,
        // sel_reg_ is reset to 0 (tail_bundle_counter_ is also reset to 0)
        int tail_bundle_counter_;

        // number of tuples that can be output each cycle
        int n_tuples_per_cycle_;

        // number of CAS (compare and swap) stages
        int n_stages_;

        // number of pipeline registers (registers inside CAS units are not counted)
        int n_pipeline_regs_;

        std::deque<std::pair<ClkCycleType,
                             std::pair<int, COOTuple*>>> new_output_data_;

        std::deque<std::pair<ClkCycleType, int>> updated_sel_reg_;

        std::deque<std::pair<ClkCycleType, int>> updated_tail_bundle_counter_;

        ClkCycle *clk_cycle_;

    public:
        MergeNetwork(int tpc, ClkCycle *c);
        ~MergeNetwork();

        void AddInputReg(COOTuple **reg);
        void AddOutputFIFO(MergeFIFO *fifo);
        void ConstructMergeNetwork();

        void Evaluate();
        void Update();
    };

} // name space spmspm

#endif // !__MERGE_NETWORK__
