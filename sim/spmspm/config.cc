#include "config.h"

namespace spmspm {

    bool Configuration::IsSpaceStr(std::string const &str) {
        int len = str.length();

        for (int i = 0; i < len; i++) {
            int c = str[i];
            if (!std::isspace(c)) {
                return false;
            }
        }

        return true;
    }

    void Configuration::SetStr(std::string const &field, std::string const &value) {
        str_map_[field] = value;
    }
    
    void Configuration::SetInt(std::string const &field, int value) {
        int_map_[field] = value;
    }
    
    void Configuration::SetFloat(std::string const &field, float value) {
        float_map_[field] = value;
    }
    
    void Configuration::ParseFile(std::string const &filename) {
        std::ifstream cf_file;

        cf_file.open(filename, std::ios::in);
        if (!cf_file.is_open()) {
            std::cout << "open file error: " << filename << "\n";
            exit(EXIT_FAILURE);
        }

        int line_counter = 0;
        while (!cf_file.eof()) {
            std::string line_str;
            size_t line_str_len;
            std::getline(cf_file, line_str);
            line_str_len = line_str.length();
            line_counter++;
            if (line_str_len > 0) {
                bool syntax_error = false;
                size_t eq_pos = line_str.find("=");
                if (eq_pos != std::string::npos) {
                    if (eq_pos == 0 || eq_pos == line_str_len-1) {
                        syntax_error = true;
                    } else {
                        std::string left_str = line_str.substr(0, eq_pos);
                        std::string right_str = line_str.substr(eq_pos+1, std::string::npos);
                        if (IsSpaceStr(left_str) || IsSpaceStr(right_str)) {
                            syntax_error = true;
                        } else {
                            // remove spaces
                            left_str.erase(std::remove_if(left_str.begin(),
                                                          left_str.end(),
                                                          [](unsigned char x){return std::isspace(x);}),
                                           left_str.end());
                            right_str.erase(std::remove_if(right_str.begin(),
                                                           right_str.end(),
                                                           [](unsigned char x){return std::isspace(x);}),
                                            right_str.end());

                            size_t p;
                            bool is_int = true;
                            try {
                                int int_value = std::stoi(right_str, &p);
                                if (p == right_str.length()) {
                                    SetInt(left_str, int_value);
                                } else {
                                    is_int = false;
                                }
                            } catch (std::invalid_argument &e1) {
                                is_int = false;
                            }

                            if (!is_int) {
                                bool is_float = true;
                                try {
                                    float float_value = std::stof(right_str, &p);
                                    if (p == right_str.length()) {
                                        SetFloat(left_str, float_value);
                                    } else {
                                        is_float = false;
                                    }
                                } catch (std::invalid_argument &e2) {
                                    is_float = false;
                                }

                                if (!is_float) {
                                    SetStr(left_str, right_str);
                                }
                            }
                        }
                    }
                } else if (!IsSpaceStr(line_str)) {
                    syntax_error = true;
                }

                if (syntax_error) {
                    std::cout << "configuration file's syntax error\n";
                    std::cout << "    line " << line_counter << ": " << line_str << "\n";
                    cf_file.close();
                    exit(EXIT_FAILURE);
                }
            }
        }

        cf_file.close();
    }
    
    std::string Configuration::GetStr(std::string const &field) {
        std::map<std::string, std::string>::const_iterator match;

        match = str_map_.find(field);
        if (match != str_map_.end()) {
            return match->second;
        } else {
            std::cout << "unknown string field: " << field << "\n";
            exit(EXIT_FAILURE);
        }
    }
    
    int Configuration::GetInt(std::string const &field) {
        std::map<std::string, int>::const_iterator match;

        match = int_map_.find(field);
        if (match != int_map_.end()) {
            return match->second;
        } else {
            std::cout << "unknown int field: " << field << "\n";
            exit(EXIT_FAILURE);
        }
    }

    float Configuration::GetFloat(std::string const &field) {
        std::map<std::string, float>::const_iterator match;

        match = float_map_.find(field);
        if (match != float_map_.end()) {
            return match->second;
        } else {
            std::cout << "unknown float field: " << field << "\n";
            exit(EXIT_FAILURE);
        }
    }

    std::string Configuration::GetType(std::string const &field) {
        std::map<std::string, std::string>::const_iterator match_str;
        match_str = str_map_.find(field);
        if (match_str != str_map_.end()) {
            return "string";
        } else {
            std::map<std::string, int>::const_iterator match_int;
            match_int = int_map_.find(field);
            if (match_int != int_map_.end()) {
                return "int";
            } else {
                std::map<std::string, float>::const_iterator match_float;
                match_float = float_map_.find(field);
                if (match_float != float_map_.end()) {
                    return "float";
                } else {
                    return "unknown";
                }
            }
        }
    }

    void Configuration::Print() {
        std::string indent_space = "    ";
        std::cout << "Current configuration:\n";
        
        for (std::map<std::string, int>::const_iterator iter = int_map_.begin();
             iter != int_map_.end(); iter++) {
            std::cout << indent_space << iter->first << ": " << iter->second
                      << " (type = int)\n";
        }
        
        for (std::map<std::string, float>::const_iterator iter = float_map_.begin();
             iter != float_map_.end(); iter++) {
            std::cout << indent_space << iter->first << ": " << iter->second
                      << " (type = float)\n";
        }
        
        for (std::map<std::string, std::string>::const_iterator iter = str_map_.begin();
             iter != str_map_.end(); iter++) {
            std::cout << indent_space << iter->first << ": " << iter->second
                      << " (type = string)\n";
        }

        std::cout << "\n";
    }

} // name space spmspm
