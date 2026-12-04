///|
fn main {
  initialize_output()
  let args = arguments()
  if args.length() == 1 && args[0] == "--help" {
    write_stdout(
      "Usage: MoonContract <request.json|->\nExit 0 accepted, 1 incompatible or invalid record, 2 invalid request.\n",
    )
    return
  }
  if args.length() != 1 || (args[0] != "-" && args[0].has_prefix("-")) {
    write_stderr("Usage: MoonContract <request.json|->\n")
    set_exit(2)
    return
  }
  let input = read_utf8(args[0])
  if input[0] != "" {
    write_stderr("io: " + input[0] + "\n")
    set_exit(2)
    return
  }
  try {
    let (report, passed) = @contract.execute(@contract.parse_json(input[1]))
    write_stdout(report.stringify() + "\n")
    if !passed {
      set_exit(1)
    }
  } catch {
    @contract.ContractError(message) => {
      write_stderr("invalid_input: " + message + "\n")
      set_exit(2)
    }
  }
}
