package netstack

import "github.com/sagernet/sing-tun"

// Every RPPairing frame starts with a magic (idevice 49e9584,
// idevice/src/remote_pairing/mod.rs:43; idevice/src/remote_pairing/socket.rs:73-74),
// and lockdownd answers with a big-endian length followed by an XML or binary
// property list (libimobiledevice 0d84d1c, src/property_list_service.c:210, 238-248).
var (
	remotePairingSignatures = []string{"RPPairing"}
	lockdownReplySignatures = []string{"<?xml", "bplist00"}
)

const lockdownLengthSize = 4

type streamSignature struct {
	offset     int
	signatures []string
	head       [12]byte
	length     int
	excluded   bool
}

func (s *streamSignature) matches(data []byte) bool {
	if s.excluded {
		return false
	}
	s.length += copy(s.head[s.length:], data)
	if s.length <= s.offset {
		return false
	}
	head := s.head[s.offset:s.length]
	possible := false
	for _, signature := range s.signatures {
		length := min(len(head), len(signature))
		if string(head[:length]) != signature[:length] {
			continue
		}
		if length == len(signature) {
			return true
		}
		possible = true
	}
	s.excluded = !possible
	return false
}

type devicePairingInspector struct {
	forward streamSignature
	reverse streamSignature
}

func newDevicePairingInspector() tun.Inspector {
	return &devicePairingInspector{
		forward: streamSignature{signatures: remotePairingSignatures},
		reverse: streamSignature{offset: lockdownLengthSize, signatures: lockdownReplySignatures},
	}
}

func (i *devicePairingInspector) InspectForward(data []byte) tun.InspectAction {
	return i.inspect(&i.forward, data)
}

func (i *devicePairingInspector) InspectReverse(data []byte) tun.InspectAction {
	return i.inspect(&i.reverse, data)
}

func (i *devicePairingInspector) inspect(stream *streamSignature, data []byte) tun.InspectAction {
	if stream.matches(data) {
		return tun.InspectReject
	}
	if i.forward.excluded && i.reverse.excluded {
		return tun.InspectAccept
	}
	return tun.InspectContinue
}
