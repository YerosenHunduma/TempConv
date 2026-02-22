package main

import (
	"fmt"
	"log"
	"net"

	pb "tempconv/backend/gen"

	"google.golang.org/grpc"
	"google.golang.org/grpc/reflection"
)

const port = 50051

func main() {
	lis, err := net.Listen("tcp", fmt.Sprintf(":%d", port))
	if err != nil {
		log.Fatalf("failed to listen: %v", err)
	}

	s := grpc.NewServer()
	pb.RegisterTempConverterServer(s, &server{})

	// Enable gRPC reflection so tools like grpcurl can explore the service.
	reflection.Register(s)

	log.Printf("TempConv gRPC server listening on :%d", port)
	if err := s.Serve(lis); err != nil {
		log.Fatalf("failed to serve: %v", err)
	}
}
