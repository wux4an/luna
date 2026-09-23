#include <iostream>
#include <map>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>
int main() {
    std::map<std::string, int> m{{"luna", 1}, {"c++", 2}};
    for (auto &[k, v] : m) std::cout << k << "=" << v << "\n";
    auto p = std::make_unique<std::vector<int>>(3, 7);
    try { throw std::runtime_error("exception"); }
    catch (const std::exception &e) { std::cout << e.what() << " " << p->size() << "\n"; }
}
