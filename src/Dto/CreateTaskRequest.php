<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

/** Corpo do POST /api/lists/{id}/tasks */
final class CreateTaskRequest
{
    public function __construct(
        #[Assert\NotBlank(message: 'O título é obrigatório.', normalizer: 'trim')]
        #[Assert\Length(max: 255, maxMessage: 'O título pode ter no máximo {{ limit }} caracteres.')]
        public readonly string $title = '',
    ) {
    }
}
