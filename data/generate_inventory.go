package main

import (
	"compress/gzip"
	"encoding/csv"
	"fmt"
	"math/rand"
	"os"
	"path/filepath"
	"strconv"
	"time"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

func main() {
	rand.Seed(time.Now().UnixNano())
	outDir := "data/out"
	must(os.MkdirAll(outDir, 0o755))

	const total = 1000000
	// products.csv.gz
	prodPath := filepath.Join(outDir, "products.csv.gz")
	pf, err := os.Create(prodPath)
	must(err)
	defer pf.Close()
	pgz := gzip.NewWriter(pf)
	defer pgz.Close()
	pcsv := csv.NewWriter(pgz)
	defer pcsv.Flush()

	cats := []string{"apparel", "electronics", "home", "toys", "grocery", "beauty"}
	for i := 1; i <= total; i++ {
		price := (rand.Intn(50000) + 100) // $1.00 - $500.00
		row := []string{
			strconv.Itoa(i),
			fmt.Sprintf("Product %d", i),
			cats[rand.Intn(len(cats))],
			strconv.Itoa(price),
		}
		must(pcsv.Write(row))
		if i%100000 == 0 {
			pcsv.Flush()
		}
	}

	// inventory.csv.gz
	invPath := filepath.Join(outDir, "inventory.csv.gz")
	iff, err := os.Create(invPath)
	must(err)
	defer iff.Close()
	igz := gzip.NewWriter(iff)
	defer igz.Close()
	icsv := csv.NewWriter(igz)
	defer icsv.Flush()
	for i := 1; i <= total; i++ {
		stock := rand.Intn(200) // 0..199
		row := []string{strconv.Itoa(i), strconv.Itoa(stock)}
		must(icsv.Write(row))
		if i%100000 == 0 {
			icsv.Flush()
		}
	}

	fmt.Printf("Wrote %s and %s\n", prodPath, invPath)
}

