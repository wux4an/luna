// The benchmark's reference: the same hello world with Go's net/http
// (bench.sh builds and runs it in a container like luna's server).
package main

import (
	"log"
	"net/http"
)

func main() {
	http.HandleFunc("GET /", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		w.Write([]byte("hello, luna"))
	})
	log.Fatal(http.ListenAndServe("127.0.0.1:18081", nil))
}
