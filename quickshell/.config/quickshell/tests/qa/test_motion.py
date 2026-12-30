"""python3 -m unittest test_motion"""
import unittest

from qalib import motion


def trace(*rows, step=16, resized=()):
    """One item whose state on each frame is a row: x, opacity, uncut part."""
    frames = [[n * step, [[0, x, 0, 50, 50, opacity, part]] if n == 0 or rows[n - 1] != (x, opacity, part) else [], n in resized]
              for n, (x, opacity, part) in enumerate(rows)]
    return {"window": "w", "items": [{"path": "Card", "text": ""}], "frames": frames}


def kinds(*rows, **more):
    return [p["kind"] for p in motion.analyse(trace(*rows, **more))["problems"]]


class Motion(unittest.TestCase):
    def test_a_smooth_slide_is_fine(self):
        self.assertEqual(kinds(*((x, 1, 1) for x in (0, 10, 30, 60, 90, 110, 118, 120))), [])

    def test_a_step_out_of_nowhere_is_a_jump(self):
        self.assertEqual(kinds((0, 1, 1), (1, 1, 1), (2, 1, 1), (60, 1, 1), (61, 1, 1)), ["jump"])

    def test_a_jump_nobody_sees_is_fine(self):
        self.assertEqual(kinds((0, 0, 1), (60, 0, 1), (60, 0.5, 1), (60, 1, 1)), [])

    def test_a_window_getting_its_size_moves_nothing(self):
        self.assertEqual(kinds((0, 1, 1), (60, 1, 1), (60, 1, 1), resized=(1,)), [])

    def test_fading_out_and_back_is_a_flicker(self):
        self.assertEqual(kinds((0, 1, 1), (0, 0.4, 1), (0, 0.9, 1), (0, 1, 1)), ["flicker"])

    def test_a_fade_is_fine(self):
        self.assertEqual(kinds(*((0, o / 10, 1) for o in range(11))), [])

    def test_cut_off_only_while_moving(self):
        self.assertEqual(kinds((0, 1, 1), *(((n % 2) / 10, 1, 0.2) for n in range(6)), (0, 1, 1)), ["cut off"])

    def test_scrolled_out_of_view_is_fine(self):
        self.assertEqual(kinds((0, 1, 1), *((n, 1, 0.2) for n in range(1, 6)), (6, 1, 0)), [])

    def test_a_missed_frame(self):
        slow = trace(*((x, 1, 1) for x in (0, 5, 10, 15)))
        slow["frames"][2][0] += 60
        slow["frames"][3][0] += 60
        self.assertEqual([p["kind"] for p in motion.analyse(slow)["problems"]], ["slow frame"])

    def test_one_odd_frame_is_a_flash(self):
        dark, light, pale = bytes([20] * 16), bytes([200] * 16), bytes([21] * 16)
        self.assertEqual([p["kind"] for p in motion.analyse_pixels([dark, dark, light, dark, pale], 60)["problems"]], ["flash"])
        self.assertEqual(motion.analyse_pixels([dark, dark, light, light, light], 60)["problems"], [])


if __name__ == "__main__":
    unittest.main()
