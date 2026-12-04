import { Router } from 'express';

import { requireAuth } from '../../core/authMiddleware.js';
import { param } from '../../core/http.js';
import { certificateService, type Actor } from './certificate.service.js';

const router = Router();

const actorOf = (req: { auth?: Actor }): Actor => req.auth!;

// Public verification — no auth required.
router.get('/verify/:code', async (req, res, next) => {
  try {
    res.json(await certificateService.verify(param(req, 'code')));
  } catch (err) {
    next(err);
  }
});

router.use(requireAuth);

router.get('/course/:courseId/eligibility', async (req, res, next) => {
  try {
    res.json(await certificateService.eligibility(actorOf(req), param(req, 'courseId')));
  } catch (err) {
    next(err);
  }
});

router.post('/course/:courseId/issue', async (req, res, next) => {
  try {
    const result = await certificateService.issue(actorOf(req), param(req, 'courseId'));
    res.status(result.issued ? 201 : 200).json(result);
  } catch (err) {
    next(err);
  }
});

router.get('/course/:courseId', async (req, res, next) => {
  try {
    res.json(await certificateService.getMine(actorOf(req), param(req, 'courseId')));
  } catch (err) {
    next(err);
  }
});

router.get('/course/:courseId/download', async (req, res, next) => {
  try {
    const { filename, buffer } = await certificateService.downloadMine(actorOf(req), param(req, 'courseId'));
    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Disposition', `attachment; filename="${filename}"`);
    res.send(buffer);
  } catch (err) {
    next(err);
  }
});

export const certificateRoutes = router;
