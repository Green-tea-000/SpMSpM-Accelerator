#ifndef __CAS__
#define __CAS__


#include <utility>
#include <cassert>
#include <deque>
#include "data_type.h"
#include "clk_cycle.h"


namespace spmspm {

    enum CASDataRegID {
        kCASPipelineReg1,
        kCASPipelineReg2,
        kCASOutputReg1,
        kCASOutputReg2
    };

    class CAS {
    private:
        COOTuple **input_reg1_;
        COOTuple **input_reg2_;
        COOTuple **output_reg1_;
        COOTuple **output_reg2_;

        int sel_reg_;
        COOTuple *pipeline_reg1_;
        COOTuple *pipeline_reg2_;

        std::deque<std::pair<ClkCycleType, int>> updated_sel_reg_;
        std::deque<std::pair<ClkCycleType,
                             std::pair<CASDataRegID, COOTuple*>>> updated_data_regs_;

        ClkCycle *clk_cycle_;

        // 2-to-1 multiplexer
        void Mux_2to1(COOTuple *in1, COOTuple *in2, int sel, COOTuple *&out);

    public:
        CAS(COOTuple **in1, COOTuple **in2, COOTuple **out1, COOTuple **out2, ClkCycle *c);
        ~CAS();

        void Evaluate();
        void Update();
    };

} // name space spmspm

#endif // !__CAS__
