// Long-lived sound player for bells.zsh, which builds and starts it. Reads "ok" / "fail" lines
// from a FIFO and plays the matching system sound.
//
// Why not afplay per command: on macOS 15 coreaudiod leaks ~2 MB and ~27 Mach ports for every
// short-lived audio client process and never frees them, so an afplay per prompt grows it to
// GBs (and audio starts stuttering). One process playing every sound is one client.
//
//   bellsd <fifo> [volume 0-1]
import AVFoundation
import Foundation

let args = CommandLine.arguments
guard args.count >= 2 else {
  FileHandle.standardError.write("usage: bellsd <fifo> [volume]\n".data(using: .utf8)!)
  exit(2)
}
let fifo = args[1]
let volume = args.count >= 3 ? Float(args[2]) ?? 1 : 1

// One instance per FIFO: a second one exits straight away
let lockFd = open(fifo + ".lock", O_CREAT | O_RDWR, 0o600)
if lockFd < 0 || flock(lockFd, LOCK_EX | LOCK_NB) != 0 { exit(0) }

// Stops each player once it finishes: a prepared player keeps an output context open in
// coreaudiod, which holds a PreventUserIdleSystemSleep assertion (the Mac never idles to sleep)
final class Stopper: NSObject, AVAudioPlayerDelegate {
  func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully _: Bool) { p.stop() }
}
let stopper = Stopper()

func player(_ name: String) -> AVAudioPlayer? {
  let p = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: "/System/Library/Sounds/\(name).aiff"))
  p?.volume = volume
  p?.delegate = stopper
  return p
}
let sounds: [String: AVAudioPlayer] = [
  "ok": player("Frog"),
  "fail": player("Sosumi"),
].compactMapValues { $0 }

unlink(fifo)
guard mkfifo(fifo, 0o600) == 0 else { exit(1) }
// Opened read-write so there's always a writer: reads block instead of hitting EOF when the
// last shell closes it
let fd = open(fifo, O_RDWR)
guard fd >= 0 else { exit(1) }

Thread.detachNewThread {
  let file = fdopen(fd, "r")
  var line: UnsafeMutablePointer<CChar>? = nil
  var cap = 0
  while getline(&line, &cap, file) > 0 {
    let word = String(cString: line!).trimmingCharacters(in: .whitespacesAndNewlines)
    guard let p = sounds[word] else { continue }
    DispatchQueue.main.async {
      // Restart rather than overlap, so a burst of prompts doesn't stack up copies
      p.currentTime = 0
      p.play()
    }
  }
  exit(0)
}
dispatchMain()
