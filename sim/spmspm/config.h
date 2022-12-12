#ifndef __CONFIG__
#define __CONFIG__

#include <iostream>
#include <fstream>
#include <cstdlib>
#include <string>
#include <map>
#include <cctype>
#include <algorithm>

namespace spmspm {

    class Configuration {
    private:
        std::map<std::string, std::string> str_map_;
        std::map<std::string, int> int_map_;
        std::map<std::string, float> float_map_;

        bool IsSpaceStr(std::string const &str);

    public:
        Configuration() {};
        ~Configuration() {};
        void SetStr(std::string const &field, std::string const &value);
        void SetInt(std::string const &field, int value);
        void SetFloat(std::string const &field, float value);
        void ParseFile(std::string const &filename);
        std::string GetStr(std::string const &field);
        int GetInt(std::string const &field);
        float GetFloat(std::string const &field);
        std::string GetType(std::string const &field);
        void Print();
    };

} // name space spmspm

#endif // !__CONFIG__
