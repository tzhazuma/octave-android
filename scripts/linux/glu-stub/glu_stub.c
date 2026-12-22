/* Stub libGLU for Android.
 *
 * gl4es provides desktop GL entry points on top of GLES, but not GLU. Octave
 * references GLU for its tessellator (OpenGL vector printing via gl2ps) and
 * gluErrorString. These stubs keep the link complete; tessellation-based
 * PostScript/PDF export is a no-op, on-screen rendering is unaffected.
 */
#include <GL/glu.h>
#include <stddef.h>

static const GLubyte glu_version_string[] = "1.3 Android stub";
static const GLubyte glu_ext_string[] = "GLU_EXT_object_space_tess GLU_EXT_nurbs_tessellator";
static const GLubyte glu_err_invalid_enum[] = "invalid enumerant";
static const GLubyte glu_err_invalid_value[] = "invalid value";
static const GLubyte glu_err_out_of_memory[] = "out of memory";
static const GLubyte glu_err_unknown[] = "unknown error";

const GLubyte *gluErrorString (GLenum errCode)
{
  switch (errCode)
    {
    case GLU_INVALID_ENUM: return glu_err_invalid_enum;
    case GLU_INVALID_VALUE: return glu_err_invalid_value;
    case GLU_OUT_OF_MEMORY: return glu_err_out_of_memory;
    default: return glu_err_unknown;
    }
}

const GLubyte *gluGetString (GLenum name)
{
  switch (name)
    {
    case GLU_VERSION: return glu_version_string;
    case GLU_EXTENSIONS: return glu_ext_string;
    default: return NULL;
    }
}

void gluTessProperty (GLUtesselator *tess, GLenum which, GLdouble data) { (void) tess; (void) which; (void) data; }
void gluGetTessProperty (GLUtesselator *tess, GLenum which, GLdouble *data) { (void) tess; (void) which; if (data) *data = 0.0; }
void gluTessNormal (GLUtesselator *tess, GLdouble x, GLdouble y, GLdouble z) { (void) tess; (void) x; (void) y; (void) z; }
void gluTessCallback (GLUtesselator *tess, GLenum which, _GLUfuncptr fn) { (void) tess; (void) which; (void) fn; }
void gluTessBeginPolygon (GLUtesselator *tess, GLvoid *data) { (void) tess; (void) data; }
void gluTessBeginContour (GLUtesselator *tess) { (void) tess; }
void gluTessVertex (GLUtesselator *tess, GLdouble coords[3], GLvoid *data) { (void) tess; (void) coords; (void) data; }
void gluTessEndContour (GLUtesselator *tess) { (void) tess; }
void gluTessEndPolygon (GLUtesselator *tess) { (void) tess; }
void gluDeleteTess (GLUtesselator *tess) { (void) tess; }
GLUtesselator *gluNewTess (void) { return (GLUtesselator *) 0; }
void gluBeginPolygon (GLUtesselator *tess) { (void) tess; }
void gluNextContour (GLUtesselator *tess, GLenum type) { (void) tess; (void) type; }
void gluEndPolygon (GLUtesselator *tess) { (void) tess; }

void gluBeginCurve (GLUnurbs *nobj) { (void) nobj; }
void gluBeginSurface (GLUnurbs *nobj) { (void) nobj; }
void gluBeginTrim (GLUnurbs *nobj) { (void) nobj; }
void gluEndCurve (GLUnurbs *nobj) { (void) nobj; }
void gluEndSurface (GLUnurbs *nobj) { (void) nobj; }
void gluEndTrim (GLUnurbs *nobj) { (void) nobj; }
void gluNurbsCurve (GLUnurbs *nobj, GLint nknots, GLfloat *knot, GLint stride, GLfloat *ctlarray, GLint order, GLenum type) { (void) nobj; (void) nknots; (void) knot; (void) stride; (void) ctlarray; (void) order; (void) type; }
void gluNurbsSurface (GLUnurbs *nobj, GLint sknot_count, GLfloat *sknot, GLint tknot_count, GLfloat *tknot, GLint s_stride, GLint t_stride, GLfloat *ctlarray, GLint sorder, GLint torder, GLenum type) { (void) nobj; (void) sknot_count; (void) sknot; (void) tknot_count; (void) tknot; (void) s_stride; (void) t_stride; (void) ctlarray; (void) sorder; (void) torder; (void) type; }
void gluPwlCurve (GLUnurbs *nobj, GLint count, GLfloat *array, GLint stride, GLenum type) { (void) nobj; (void) count; (void) array; (void) stride; (void) type; }
void gluNurbsProperty (GLUnurbs *nobj, GLenum property, GLfloat value) { (void) nobj; (void) property; (void) value; }
void gluGetNurbsProperty (GLUnurbs *nobj, GLenum property, GLfloat *value) { (void) nobj; (void) property; if (value) *value = 0.0f; }
void gluLoadSamplingMatrices (GLUnurbs *nobj, const GLfloat modelView[16], const GLfloat projection[16], const GLint viewport[4]) { (void) nobj; (void) modelView; (void) projection; (void) viewport; }
void gluDeleteNurbsRenderer (GLUnurbs *nobj) { (void) nobj; }
GLUnurbs *gluNewNurbsRenderer (void) { return (GLUnurbs *) 0; }

void gluLookAt (GLdouble eyeX, GLdouble eyeY, GLdouble eyeZ, GLdouble centerX, GLdouble centerY, GLdouble centerZ, GLdouble upX, GLdouble upY, GLdouble upZ) { (void) eyeX; (void) eyeY; (void) eyeZ; (void) centerX; (void) centerY; (void) centerZ; (void) upX; (void) upY; (void) upZ; }
void gluOrtho2D (GLdouble left, GLdouble right, GLdouble bottom, GLdouble top) { (void) left; (void) right; (void) bottom; (void) top; }
void gluPerspective (GLdouble fovy, GLdouble aspect, GLdouble zNear, GLdouble zFar) { (void) fovy; (void) aspect; (void) zNear; (void) zFar; }
void gluPickMatrix (GLdouble x, GLdouble y, GLdouble width, GLdouble height, GLint viewport[4]) { (void) x; (void) y; (void) width; (void) height; (void) viewport; }
GLint gluProject (GLdouble objX, GLdouble objY, GLdouble objZ, const GLdouble model[16], const GLdouble proj[16], const GLint viewport[4], GLdouble *winX, GLdouble *winY, GLdouble *winZ) { (void) objX; (void) objY; (void) objZ; (void) model; (void) proj; (void) viewport; if (winX) *winX = 0.0; if (winY) *winY = 0.0; if (winZ) *winZ = 0.0; return GL_FALSE; }
GLint gluUnProject (GLdouble winX, GLdouble winY, GLdouble winZ, const GLdouble model[16], const GLdouble proj[16], const GLint viewport[4], GLdouble *objX, GLdouble *objY, GLdouble *objZ) { (void) winX; (void) winY; (void) winZ; (void) model; (void) proj; (void) viewport; if (objX) *objX = 0.0; if (objY) *objY = 0.0; if (objZ) *objZ = 0.0; return GL_FALSE; }
GLint gluUnProject4 (GLdouble winX, GLdouble winY, GLdouble winZ, GLdouble clipW, const GLdouble model[16], const GLdouble proj[16], const GLint viewport[4], GLdouble nearVal, GLdouble farVal, GLdouble *objX, GLdouble *objY, GLdouble *objZ, GLdouble *objW) { (void) winX; (void) winY; (void) winZ; (void) clipW; (void) model; (void) proj; (void) viewport; (void) nearVal; (void) farVal; if (objX) *objX = 0.0; if (objY) *objY = 0.0; if (objZ) *objZ = 0.0; if (objW) *objW = 0.0; return GL_FALSE; }
GLint gluScaleImage (GLenum format, GLsizei widthin, GLsizei heightin, GLenum typein, const void *datain, GLsizei widthout, GLsizei heightout, GLenum typeout, void *dataout) { (void) format; (void) widthin; (void) heightin; (void) typein; (void) datain; (void) widthout; (void) heightout; (void) typeout; (void) dataout; return GL_FALSE; }
GLint gluBuild1DMipmapLevels (GLenum target, GLint internalFormat, GLsizei width, GLenum format, GLenum type, GLint level, GLint base, GLint max, const void *data) { (void) target; (void) internalFormat; (void) width; (void) format; (void) type; (void) level; (void) base; (void) max; (void) data; return GL_FALSE; }
GLint gluBuild1DMipmaps (GLenum target, GLint internalFormat, GLsizei width, GLenum format, GLenum type, const void *data) { (void) target; (void) internalFormat; (void) width; (void) format; (void) type; (void) data; return GL_FALSE; }
GLint gluBuild2DMipmapLevels (GLenum target, GLint internalFormat, GLsizei width, GLsizei height, GLenum format, GLenum type, GLint level, GLint base, GLint max, const void *data) { (void) target; (void) internalFormat; (void) width; (void) height; (void) format; (void) type; (void) level; (void) base; (void) max; (void) data; return GL_FALSE; }
GLint gluBuild2DMipmaps (GLenum target, GLint internalFormat, GLsizei width, GLsizei height, GLenum format, GLenum type, const void *data) { (void) target; (void) internalFormat; (void) width; (void) height; (void) format; (void) type; (void) data; return GL_FALSE; }
GLint gluBuild3DMipmapLevels (GLenum target, GLint internalFormat, GLsizei width, GLsizei height, GLsizei depth, GLenum format, GLenum type, GLint level, GLint base, GLint max, const void *data) { (void) target; (void) internalFormat; (void) width; (void) height; (void) depth; (void) format; (void) type; (void) level; (void) base; (void) max; (void) data; return GL_FALSE; }
GLint gluBuild3DMipmaps (GLenum target, GLint internalFormat, GLsizei width, GLsizei height, GLsizei depth, GLenum format, GLenum type, const void *data) { (void) target; (void) internalFormat; (void) width; (void) height; (void) depth; (void) format; (void) type; (void) data; return GL_FALSE; }

GLUquadric *gluNewQuadric (void) { return (GLUquadric *) 0; }
void gluDeleteQuadric (GLUquadric *state) { (void) state; }
void gluQuadricNormals (GLUquadric *quadObject, GLenum gluNormals) { (void) quadObject; (void) gluNormals; }
void gluQuadricOrientation (GLUquadric *quadObject, GLenum gluOrientation) { (void) quadObject; (void) gluOrientation; }
void gluQuadricDrawStyle (GLUquadric *quadObject, GLenum gluDrawStyle) { (void) quadObject; (void) gluDrawStyle; }
void gluQuadricTexture (GLUquadric *quadObject, GLboolean textureCoords) { (void) quadObject; (void) textureCoords; }
void gluQuadricCallback (GLUquadric *qobj, GLenum which, _GLUfuncptr fn) { (void) qobj; (void) which; (void) fn; }
void gluSphere (GLUquadric *qobj, GLdouble radius, GLint slices, GLint stacks) { (void) qobj; (void) radius; (void) slices; (void) stacks; }
void gluCylinder (GLUquadric *qobj, GLdouble baseRadius, GLdouble topRadius, GLdouble height, GLint slices, GLint stacks) { (void) qobj; (void) baseRadius; (void) topRadius; (void) height; (void) slices; (void) stacks; }
void gluDisk (GLUquadric *qobj, GLdouble innerRadius, GLdouble outerRadius, GLint slices, GLint loops) { (void) qobj; (void) innerRadius; (void) outerRadius; (void) slices; (void) loops; }
void gluPartialDisk (GLUquadric *qobj, GLdouble innerRadius, GLdouble outerRadius, GLint slices, GLint loops, GLdouble startAngle, GLdouble sweepAngle) { (void) qobj; (void) innerRadius; (void) outerRadius; (void) slices; (void) loops; (void) startAngle; (void) sweepAngle; }
