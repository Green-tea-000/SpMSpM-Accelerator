#include "experimental/xrt_kernel.h"
#include "experimental/xrt_uuid.h"
#include <iostream>
#include <fstream>
#include <string>
#include <unistd.h>
#include <iomanip>
#include <cstdlib>
#include <string.h>


#define DEVICE_ID      (0)

#define ISEQ_LEN       (200)
#define ISEQ_DATA_SIZE (16) // in bytes
#define ISEQ_SIZE      (ISEQ_LEN * ISEQ_DATA_SIZE) // in bytes

#define OSEQ_LEN       (200)
#define OSEQ_DATA_SIZE (128) // in bytes
#define OSEQ_SIZE      (OSEQ_LEN * OSEQ_DATA_SIZE) // in bytes


// function to write binary file
void WriteBinFile(const char *file_name, int file_size, char *write_buffer) {
    std::ofstream output_file(file_name, std::ios::out | std::ios::binary);
    output_file.write(write_buffer, file_size);
    output_file.close();
}


// function to read binary file
void ReadBinFile(const char *file_name, int file_size, char *read_buffer) {
    std::ifstream input_file(file_name, std::ios::in | std::ios::binary);
    input_file.read(read_buffer, file_size);
    input_file.close();
}


// compare byte data of two arrays
int DataCompare(char *out_data, char *ref_data, int byte_num) {
    int err_num = 0;
    for (int i = 0; i < byte_num; i++) {
        if (out_data[i] != ref_data[i]) {
            err_num++;
        }
    }
    return err_num;
}


// compute time duration
float TimeDuration(timeval start_time, timeval end_time)
{
    return ((end_time.tv_sec - start_time.tv_sec) * 1000 * 1000 + end_time.tv_usec - start_time.tv_usec) / 1000.0;
}


int main(int argc, char *argv[]) {
    std::string xclbin_file = "krnl_mt_hw_emu.xclbin";

    // load xclbin file
    std::cout << "load " << xclbin_file << "\n";
    xrt::device device = xrt::device(DEVICE_ID);
    xrt::uuid xclbin_uuid = device.load_xclbin(xclbin_file);
   
    // create kernel objects
    std::cout << "create kernels" << "\n";
    xrt::kernel kernel_krnl_mt = xrt::kernel(device, xclbin_uuid, 
                                             "krnl_mt",
                                             xrt::kernel::cu_access_mode::exclusive);

    std::vector <xrt::kernel> kernel_strm_issue;
    kernel_strm_issue.push_back(xrt::kernel(device, xclbin_uuid,
                                            "strm_issue:{strm_issue_1}",
                                            xrt::kernel::cu_access_mode::exclusive));
    kernel_strm_issue.push_back(xrt::kernel(device, xclbin_uuid,
                                            "strm_issue:{strm_issue_2}",
                                            xrt::kernel::cu_access_mode::exclusive));
    kernel_strm_issue.push_back(xrt::kernel(device, xclbin_uuid,
                                            "strm_issue:{strm_issue_3}",
                                            xrt::kernel::cu_access_mode::exclusive));
    kernel_strm_issue.push_back(xrt::kernel(device, xclbin_uuid,
                                            "strm_issue:{strm_issue_4}",
                                            xrt::kernel::cu_access_mode::exclusive));
    kernel_strm_issue.push_back(xrt::kernel(device, xclbin_uuid,
                                            "strm_issue:{strm_issue_5}",
                                            xrt::kernel::cu_access_mode::exclusive));
    kernel_strm_issue.push_back(xrt::kernel(device, xclbin_uuid,
                                            "strm_issue:{strm_issue_6}",
                                            xrt::kernel::cu_access_mode::exclusive));
    kernel_strm_issue.push_back(xrt::kernel(device, xclbin_uuid,
                                            "strm_issue:{strm_issue_7}",
                                            xrt::kernel::cu_access_mode::exclusive));
    kernel_strm_issue.push_back(xrt::kernel(device, xclbin_uuid,
                                            "strm_issue:{strm_issue_8}",
                                            xrt::kernel::cu_access_mode::exclusive));

    std::vector <xrt::kernel> kernel_strm_dump;
    kernel_strm_dump.push_back(xrt::kernel(device, xclbin_uuid,
                                           "strm_dump:{strm_dump_1}",
                                           xrt::kernel::cu_access_mode::exclusive));

    // get memory bank groups
    xrtMemoryGroup bank_grp_strm_issue = kernel_strm_issue[0].group_id(1);
    xrtMemoryGroup bank_grp_strm_dump = kernel_strm_dump[0].group_id(1);

    // create device buffer objects
    std::cout << "create input and output device buffers" << "\n";
    std::vector <xrt::bo> buffer_strm_issue;
    std::vector <xrt::bo> buffer_strm_dump;

    for (int i = 0; i < 8; i++) {
        buffer_strm_issue.push_back(xrt::bo(device, ISEQ_SIZE, xrt::bo::flags::normal, bank_grp_strm_issue));
    }
    buffer_strm_dump.push_back(xrt::bo(device, OSEQ_SIZE, xrt::bo::flags::normal, bank_grp_strm_dump));

    // create kernel runner instance
    xrt::run run_mt(kernel_krnl_mt);  // runner for krnl_mt
    std::vector <xrt::run> run_strm_issue; // runner for strm_issue
    std::vector <xrt::run> run_strm_dump; // runner for strm_dump
    for (int i = 0; i < 8; i++) {
        run_strm_issue.push_back(xrt::run(kernel_strm_issue[i]));
    }
    run_strm_dump.push_back(xrt::run(kernel_strm_dump[0]));


    struct timeval kernels_start_time, kernels_finish_time; // kernel execution time record

    // create host buffer for output data check
    char *output_data;
    output_data = new char[OSEQ_SIZE];

    // write data into input device buffer of strm_issue kernels
    std::cout << "transfer data into device buffer" << "\n";
    for (int i = 0; i < 8; i++) {
        char *input_data;
        input_data = new char[ISEQ_SIZE];
        std::string input_data_file = "datagen/mtdata/iseq_" + std::to_string(i) + ".bin";
        ReadBinFile(input_data_file.c_str(), ISEQ_SIZE, input_data);
        
        buffer_strm_issue[i].write(input_data);
        buffer_strm_issue[i].sync(XCL_BO_SYNC_BO_TO_DEVICE);
    }

    // set kernel arguments for strm_issue and strm_dump kernels
    for (int i = 0; i < 8; i++) {
        run_strm_issue[i].set_arg(1, buffer_strm_issue[i]); // memory pointer
        run_strm_issue[i].set_arg(2, ISEQ_SIZE); // transfer byte size
    }
    run_strm_dump[0].set_arg(1, buffer_strm_dump[0]); // memory pointer
    run_strm_dump[0].set_arg(2, OSEQ_SIZE); // transfer byte size

    // kernel execution
    std::cout << "start strm_issue and strm_dump kernels" << "\n";
    gettimeofday(&kernels_start_time, NULL);
    // for (int i = 0; i < 8; i++) {
    //     run_strm_issue[i].start();
    // }
    run_strm_issue[0].start();
    run_strm_dump[0].start();
    // for (int i = 0; i < 8; i++) {
    //     run_strm_issue[i].wait();
    // }
    run_strm_issue[0].wait();
    run_strm_dump[0].wait();
    gettimeofday(&kernels_finish_time, NULL);
    float kernel_execution_time = TimeDuration(kernels_start_time, kernels_finish_time);
    std::cout << "kernel run finish: execution time = " << kernel_execution_time << " ms\n";

    // read data from output device buffer of strm_dump kernel
    std::cout << "transfer data from device buffer" << "\n";
    buffer_strm_dump[0].sync(XCL_BO_SYNC_BO_FROM_DEVICE);
    buffer_strm_dump[0].read(output_data);

    WriteBinFile("oseq.bin", OSEQ_SIZE, output_data);

    exit(EXIT_SUCCESS);
}
