"""
Formal Verification Integration
Uses Yosys equiv_check for logic equivalence verification
"""

import subprocess
from pathlib import Path
from typing import Dict, Optional, List
import re


class FormalVerifier:
    """Performs formal equivalence checking using Yosys"""
    
    def __init__(self, enable_verification: bool = False):
        self.enable_verification = enable_verification
        self.yosys_available = self._check_yosys()
    
    def _check_yosys(self) -> bool:
        """Check if Yosys is available"""
        try:
            result = subprocess.run(
                ["yosys", "-V"],
                capture_output=True,
                text=True,
                timeout=5
            )
            return result.returncode == 0
        except (FileNotFoundError, subprocess.TimeoutExpired):
            return False
    
    def equiv_check(
        self,
        ref_hdl: Path,
        gen_hdl: Path,
        output_dir: Path,
        timeout: int = 60
    ) -> Dict[str, any]:
        """
        Run Yosys equivalence check
        
        Args:
            ref_hdl: Path to reference HDL
            gen_hdl: Path to generated HDL
            output_dir: Directory for output files
            timeout: Timeout in seconds
            
        Returns:
            Dictionary with equivalence status and report
        """
        if not self.enable_verification or not self.yosys_available:
            return {
                "status": "skipped",
                "reason": "Formal verification disabled or Yosys not available",
                "equivalent": None
            }
        
        try:
            # Absolute paths, quoted in the script below, so that project
            # directories containing spaces do not break `read_verilog`.
            ref_hdl = Path(ref_hdl).resolve()
            gen_hdl = Path(gen_hdl).resolve()

            # Create Yosys script for equivalence check
            # NOTE: `hierarchy -top -check` is invalid: -top consumes the next
            # token as the module name, so Yosys aborts with
            # "Module `-check' not found!" before reaching equiv_make.
            # Correct form is `hierarchy -check -auto-top`.
            # equiv_induct is required as well: equiv_simple alone cannot close
            # sequential equivalence and leaves cells unproven even for two
            # identical sequential designs.
            script = f"""
# Read reference design
read_verilog "{ref_hdl}"
hierarchy -check -auto-top
proc; opt; fsm; opt; memory; opt
rename -top ref_design
design -stash ref

# Read generated design
read_verilog "{gen_hdl}"
hierarchy -check -auto-top
proc; opt; fsm; opt; memory; opt
rename -top gen_design
design -stash gen

# Equivalence check
design -copy-from ref -as ref_design ref_design
design -copy-from gen -as gen_design gen_design
equiv_make ref_design gen_design equiv
prep -top equiv
equiv_simple -seq 10
equiv_induct -seq 10
equiv_status -assert
"""
            ref_hdl = Path(ref_hdl).resolve()
            gen_hdl = Path(gen_hdl).resolve()
            script = script.replace("{ref_hdl}", str(ref_hdl)).replace("{gen_hdl}", str(gen_hdl))
            script_file = output_dir / "equiv_check.ys"
            script_file.write_text(script)
            
            # Run Yosys
            result = subprocess.run(
                ["yosys", "-s", str(script_file)],
                capture_output=True,
                text=True,
                timeout=timeout,
                cwd=str(output_dir)
            )
            
            # Parse output
            report_path = output_dir / "equiv_report.txt"
            report_path.write_text(result.stdout + "\n" + result.stderr)
            
            return self.parse_equiv_report(result.stdout, result.stderr)
            
        except subprocess.TimeoutExpired:
            return {
                "status": "timeout",
                "equivalent": None,
                "errors": ["Equivalence check timed out"]
            }
        except Exception as e:
            return {
                "status": "error",
                "equivalent": None,
                "errors": [str(e)]
            }
    
    def parse_equiv_report(
        self,
        stdout: str,
        stderr: str
    ) -> Dict[str, any]:
        """
        Extract equivalence status from Yosys output
        
        Args:
            stdout: Standard output from Yosys
            stderr: Standard error from Yosys
            
        Returns:
            Dictionary with parsed results
        """
        output = stdout + "\n" + stderr
        
        result = {
            "status": "unknown",
            "equivalent": None,
            "counterexamples": [],
            "errors": []
        }
        
        # Yosys prints "Proved 0 previously unproven $equiv cells." even when
        # nothing was proven, so a bare "Proved" substring is NOT a valid
        # success test: it reported every inequivalent design as equivalent.
        # "Trying to prove ...: failed." also appears on the successful path
        # (equiv_simple fails, equiv_induct then succeeds), so it is not a
        # valid failure test either. The authoritative signals are the final
        # cell counts and the success banner.
        counts = re.findall(
            r'Of those cells (\d+) are proven and (\d+) are unproven',
            output
        )
        if counts:
            proven, unproven = int(counts[-1][0]), int(counts[-1][1])
            result["cells_proven"] = proven
            result["cells_unproven"] = unproven
        else:
            proven = unproven = None

        if "Equivalence successfully proven" in output and (unproven in (0, None)):
            result["status"] = "proven_equivalent"
            result["equivalent"] = True
        elif unproven is not None and unproven > 0:
            # Yosys's equiv flow reports cells it could not close. That covers
            # both genuine inequivalence and designs beyond the induction
            # bound, and it does not distinguish them, so we do not claim to.
            result["status"] = "unproven"
            result["equivalent"] = None
        elif 'ERROR:' in output:
            # Yosys prefixes elaboration errors with the source location, so
            # the marker is not anchored at the start of the line.
            result["status"] = "error"
            result["errors"] = [
                ln.strip() for ln in output.split('\n') if 'ERROR:' in ln
            ][:5]
        else:
            result["status"] = "inconclusive"

        return result
    
    def suggest_fixes(self, counterexample: Dict) -> List[str]:
        """
        Convert Yosys counterexample to actionable repair hints
        
        Args:
            counterexample: Counterexample data from parse_equiv_report
            
        Returns:
            List of repair suggestions
        """
        hints = []
        
        if counterexample.get("status") in ("unproven", "counterexample"):
            hints.append("Formal equivalence could not be proven against the reference design")
            unproven = counterexample.get("cells_unproven")
            if unproven:
                hints.append(
                    f"{unproven} output bit(s) could not be proven equivalent; "
                    "check the driving logic and state update for those outputs"
                )
            if counterexample.get("counterexamples"):
                hints.append("Review counterexample to identify incorrect signal behavior")
        
        elif counterexample.get("status") == "error":
            errors = counterexample.get("errors", [])
            for error in errors[:3]:
                if "syntax" in error.lower():
                    hints.append("Syntax error detected during formal verification")
                elif "port" in error.lower():
                    hints.append("Port mismatch between reference and generated design")
        
        return hints

