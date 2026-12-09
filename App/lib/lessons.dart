import 'domain/puzzle.dart';

class Lesson {
  final String title, subtitle, instruction, goal;
  final List<Move> setup;
  const Lesson(
    this.title,
    this.subtitle,
    this.instruction,
    this.goal,
    this.setup,
  );
}

const lessons = [
  Lesson(
    'Meet the pieces',
    'Keep your bearings',
    'Hold the base level. U is the upper vertex, L and R are the front lower vertices, and B points away. The three stickers at each small tip form one piece. The three inverted triangles just below a tip form an axial piece. The six remaining pieces each have two stickers and run along an edge. Orbit the model to inspect all four faces; orbiting never changes the move names. Only a standard puzzle with nine triangles on each face is supported.',
    'Inspect the top tip, then turn the small upper tip clockwise to match the adjacent axial piece.',
    [Move(0, tip: true, inverse: true)],
  ),
  Lesson(
    'Read a turn',
    'Body and tip are different',
    'Uppercase U, L, R and B rotate the larger two-triangle-wide section around that vertex. Lowercase u, l, r and b rotate only the small tip. Look straight at the vertex from outside the puzzle: the ordinary turn is clockwise by 120 degrees. An apostrophe means counterclockwise. Two clockwise turns equal one counterclockwise turn. The blue move button demonstrates the next exact turn; undo returns to the previous state.',
    'Restore this one-turn case with an upper body turn counterclockwise. Watch the tip travel with the larger section.',
    [Move(0)],
  ),
  Lesson(
    'Match tips and axes',
    'Separate the easy rotations',
    'A tip is matched when each sticker agrees with the axial sticker beside it, even if the whole puzzle is still scrambled. Rotate only that tip until all three matches appear. Axial pieces cannot exchange vertices; each has three possible orientations. To choose a base color, use the color missing from the top axial piece. Rotate each lower body section so its axial sticker of that color faces the base. Those turns move edges too, so prepare axes before inserting edges. A body turn transports its tip and preserves the tip-to-axis match.',
    'Match the right tip to its axial piece with a right tip counterclockwise turn.',
    [Move(2, tip: true)],
  ),
  Lesson(
    'Build a matching face',
    'Track both colors of an edge',
    'A face is finished only when its edge stickers match both that face and the adjoining axial stickers. A single uniform face can still have misplaced edges. First identify an edge by its two colors. Use the model to track that edge before a turn, and check its destination after the turn. A short insertion can move an edge while restoring the axial orientations: turn one body section, turn a neighboring section, then undo the first. The exercise below is the reverse of one such insertion; use the verified three-turn route to return all pieces to their original positions. The exact solver can supply a route for other configurations.',
    'Undo the insertion in this order: left clockwise, upper counterclockwise, left counterclockwise.',
    [Move(1), Move(0), Move(1, inverse: true)],
  ),
  Lesson(
    'Finish the edges',
    'Preserve completed pieces',
    'After matching the tips and axes, examine each remaining edge as a two-color piece. A commutator turns one body section, a second section, then undoes the first and the second. It restores every axial orientation and matched tip while moving edges. In this exercise, left, upper, left inverse, upper inverse creates an edge-only case. Its reverse restores the edges. The staged learning route chooses from the twelve ordered pairs of distinct axes. These verified sequences reach every legal edge arrangement. It first brings all three base edges into their correct two-color positions, then uses a restoring sequence to finish the remaining edges. Some base edges can move temporarily inside that sequence; check them again at the end. Do not rotate a tip to fix an edge.',
    'Restore the edge-only case: upper clockwise, left clockwise, upper counterclockwise, left counterclockwise.',
    [Move(1), Move(0), Move(1, inverse: true), Move(0, inverse: true)],
  ),
  Lesson(
    'Solve and check',
    'A complete guided exercise',
    'The full demonstration uses our staged method: match the four tips to their axes, align all four axial pieces, place the three base edges so both colors match, then restore all remaining edges using four-turn commutators. A commutator is A, B, A inverse, B inverse, with A and B different body axes. All twelve pairs are legal and verified; the app chooses a sequence from your exact state. Tips stay matched and axes return after each commutator. Base edges may move temporarily within the final restoring sequence. This complete method is deliberately longer than the exact solver route. Enter the colors of all four faces on the 3D model, check the colors, then choose Show staged learning route in the player to apply this method to your own puzzle. For the shorter route, the exact solver optimizes body turns and matches tips last. The player never verifies a physical turn. If your puzzle differs, review the entered colors; never force a piece.',
    'Solve this complete case, including the independent tips. Use Solve to watch the complete solution.',
    [
      Move(0),
      Move(1, inverse: true),
      Move(2),
      Move(3),
      Move(0, inverse: true),
      Move(1),
      Move(0, tip: true),
      Move(3, tip: true, inverse: true),
    ],
  ),
];
