/* nghttp2 asks for <arpa/inet.h> and <netinet/in.h> (build.conf); Windows has them in winsock2.h. */
#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
#else
#include_next <arpa/inet.h>
#endif
